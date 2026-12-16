module Avo
  class ActionsController < Avo::ApplicationController
    include Avo::Concerns::AssociationQueryScope

    before_action :set_resource_name, :set_resource
    before_action :set_query, :set_record, :set_parent, :set_action, :verify_authorization, only: [:show, :handle]
    before_action :set_fields, only: :handle

    # Sets @record based on context:
    # - If we're on a show page (with an :id param), defer to superclass logic
    # - If on an index page with exactly one query result, assign it directly
    def set_record
      if params[:id].present?
        super
      elsif @query.size == 1
        @record = @query.first
      end
    end

    layout :choose_layout

    ORIGIN_VIEWS = %w[index show edit].freeze unless defined?(ORIGIN_VIEWS)

    def show
      # The view the modal's fields render in: form components and hidden
      # inputs. The action and the resource keep the view the action was
      # started from instead (see `origin_view`).
      @view = Avo::ViewInquirer.new("new")

      @resource.hydrate(record: @record, view: origin_view, user: _current_user, params: params)
      @fields = @action.get_fields

      build_background_url
    end

    def build_background_url
      uri = URI.parse(request.url)

      # Remove the "/actions" segment from the path
      path_without_actions = uri.path.sub("/actions", "")

      params = URI.decode_www_form(uri.query || "").to_h

      params.delete("action_id")
      params[:turbo_frame] = ACTIONS_BACKGROUND_FRAME_ID

      # Reconstruct the query string
      new_query_string = URI.encode_www_form(params)

      # Update the URI components
      uri.path = path_without_actions
      uri.query = (new_query_string == "") ? nil : new_query_string

      # Reconstruct the modified URL
      @background_url = uri.to_s
    end

    def handle
      performed_action = @action.handle_action(
        fields: @fields,
        current_user: _current_user,
        resource: @resource,
        query: @query,
        request: request
      )

      @response = performed_action.response
      respond
    rescue ActionController::UnknownFormat
      # The client asked for something other than a Turbo Stream. That is no error in the action, so Rails answers 406.
      raise
    rescue => error
      # Where Rails shows full error pages, the developer sees the error. On a 4xx (RecordInvalid, RecordNotFound) Turbo
      # reloads without showing it (#4046), so those go out as a 500, with no cause for `rescue_from` to match.
      if request.get_header("action_dispatch.show_detailed_exceptions")
        raise if ActionDispatch::ExceptionWrapper.status_code_for_exception(error.class.name) == 500
        raise ActionError.new(error), cause: nil
      end

      logger.error error.full_message(highlight: false)
      Rails.error.report(error, handled: false)

      flash.now[:error] = I18n.t("avo.action_failed")
      render turbo_stream: [turbo_stream.avo_close_modal, turbo_stream.avo_flash_alerts]
    end

    private

    def set_query
      # If the user selected all records, use the decrypted index query
      # Otherwise, find the records from the resource ids
      @query = if selected_all?
        decrypted_index_query
      else
        find_records_from_resource_ids
      end
    end

    # A record may be deleted between the moment it was checked on the index and
    # the moment the action is submitted. Only the records that are really gone drop out.
    def find_records_from_resource_ids
      ids = action_params[:fields]&.dig(:avo_resource_ids)&.split(",") || []
      return [] if ids.empty?

      @resource.find_records(ids, params: params).compact.uniq
    end

    def set_fields
      @fields = action_params[:fields].except(:avo_resource_ids, :avo_index_query)
    end

    def action_params
      @action_params ||= params.permit(
        :id, :authenticity_token, :resource_name, :action_id, :button, :arguments, :view_type, :resource_view, :via_related_name, :via_resource_class, :via_record_id, fields: {}
      )
    end

    def set_action
      selected_action_class = action_class
      return if performed? || selected_action_class.nil?

      @action = selected_action_class.new(
        record: @record,
        resource: @resource,
        user: _current_user,
        view: origin_view,
        arguments: BaseAction.decode_arguments(params[:arguments] || params.dig(:fields, :arguments)) || {},
        query: @query,
        index_query: decrypted_index_query,
        parent_record: @parent_record,
        parent_resource: @parent_resource
      )

      # Fetch action's fields
      @action.fields
    end

    # The panel's parent arrives as request params, so it is looked up the way the panel loaded it, and the run
    # asks what the panel's Actions button asked: that the user may view the association and act on it.
    def set_parent
      return if params[:via_resource_class].blank? || params[:via_record_id].blank? || params[:via_related_name].blank?

      field = set_parent_from_via_params(association: params[:via_related_name], resource_class: @resource.class)

      raise Avo::NotAuthorizedError.new unless act_on_association_authorized?(field)
    end

    # Mirrors the `act_on_{association}?` check that shows the Actions button in the panel.
    def act_on_association_authorized?(field)
      return true unless Avo.configuration.authorization_enabled?

      association_name = BaseResource.valid_association_name(@parent_record, field.association_name)
      return true if association_name.blank?

      service = @parent_resource.authorization(user: _current_user)
      method_name = :"act_on_#{association_name}?"

      if service.has_method?(method_name, raise_exception: false)
        service.authorize_action(method_name, record: @parent_record, raise_exception: false)
      else
        !Avo.configuration.explicit_authorization
      end
    end

    # The view the action was started from: index, show, or edit. The action
    # link and the modal form both carry it as `resource_view`, but that is a
    # request param, so it is trusted only as far as the route backs it up: a
    # show or edit page always has a record in the URL, and an index row action
    # legitimately posts to the record path. Anything else (a hand-built link
    # without the param, a form view, an arbitrary value) falls back to what the
    # route implies, so an `authorize` block reading `view` cannot be satisfied
    # by a crafted request.
    def origin_view
      @origin_view ||= begin
        requested = action_params[:resource_view].to_s
        route_backed = requested == "index" || (requested.in?(ORIGIN_VIEWS) && params[:id].present?)
        implied = params[:id].present? ? :show : :index

        Avo::ViewInquirer.new(route_backed ? requested : implied)
      end
    end

    def action_class
      @resource.hydrate(view: origin_view, user: _current_user, params: params)

      registered_action = @resource.find_action(params[:action_id])

      if registered_action.nil?
        if Rails.env.development?
          raise Avo::ActionNotRegisteredError.new(params[:action_id], @resource.class)
        end

        flash[:alert] = I18n.t("avo.failed")
        redirect_to request.referer || resources_path(resource: @resource)
        return
      end

      registered_action[:class]
    end

    def respond
      # Flash the messages collected from the action
      flash_messages

      # Always execute turbo_stream.avo_close_modal on all responses, including redirects
      # Exclude response types intended to keep the modal open
      # This ensures the modal frame refreshes, preventing it from retaining the SRC of the previous action
      # and avoids re-triggering that SRC during back navigation
      respond_to do |format|
        format.turbo_stream do
          turbo_response = case @response[:type]
          when :keep_modal_open
            # Only render the flash messages if the action keeps the modal open
            turbo_stream.avo_flash_alerts
          when :download
            # The download itself is prepended below. Remove the modal and flash the messages.
            [
              turbo_stream.avo_close_modal,
              turbo_stream.avo_flash_alerts
            ]
          when :navigate_to_action
            # The next action runs from the same panel, so it gets the same parent.
            src, _ = @response[:action].link_arguments(
              resource: @action.resource,
              **@action.parent_query,
              via_related_name: params[:via_related_name],
              **@response[:navigate_to_action_args]
            )

            turbo_stream.avo_turbo_frame_set_src(Avo::MODAL_FRAME_ID, src)
          when :redirect
            [
              turbo_stream.avo_close_modal,
              turbo_stream.avo_redirect_to(
                Avo::ExecutionContext.new(target: @response[:path]).handle,
                **@response[:redirect_args]
              )
            ]
          when :close_modal
            # Close the modal and flash the messages
            [
              turbo_stream.avo_close_modal,
              turbo_stream.avo_flash_alerts
            ]
          else
            # Reload the page
            back_path = request.referer || params[:referrer].presence || resources_path(resource: @resource)

            [
              turbo_stream.avo_close_modal,
              turbo_stream.avo_redirect_to(back_path)
            ]
          end

          responses = if @action.appended_turbo_streams.present?
            Array(turbo_response) + Array(instance_exec(&@action.appended_turbo_streams))
          else
            Array(turbo_response)
          end

          # Trigger the download first, whatever the response type is. This way an action
          # can download a file and still reload or redirect the page afterwards.
          if (file = @response[:download]).present?
            responses.unshift(
              turbo_stream.avo_download(content: Base64.encode64(file[:path]), filename: file[:filename])
            )
          end

          render turbo_stream: responses
        end
      end
    end

    def get_messages
      default_message = {
        type: :info,
        body: I18n.t("avo.action_ran_successfully")
      }

      return [default_message] if @response[:messages].blank?

      @response[:messages].select do |message|
        # Remove the silent placeholder messages
        message[:type] != :silent
      end
    end

    def decrypted_index_query
      @decrypted_index_query ||= if encrypted_query.present? && encrypted_query != "select_all_disabled"
        Avo::Services::EncryptionService.decrypt(message: encrypted_query, purpose: :select_all, serializer: Marshal)
      end
    end

    def encrypted_query
      @encrypted_query ||= action_params[:fields]&.dig(:avo_index_query)
    end

    def flash_messages
      get_messages.each do |message|
        flash[message[:type]] = {
          body: message[:body],
          timeout: message[:timeout]
        }
      end
    end

    def selected_all?
      action_params[:fields]&.dig(:avo_selected_all) == "true"
    end

    def verify_authorization
      raise Avo::NotAuthorizedError.new unless @action.authorized? && act_on_authorized?
    end

    # The Actions button asks `act_on?`, so the run asks it too, of every record it names: the one in
    # the URL and the selected ids. With none, the model class stands in, as on the index. A select-all
    # run is the index query the button already allowed, and is not loaded here to ask it row by row.
    def act_on_authorized?
      records = [@record, *(@query unless selected_all?)].compact

      (records.presence || [@resource.model_class]).all? do |record|
        @resource.authorization.authorize_action(:act_on, record:, raise_exception: false)
      end
    end
  end
end
