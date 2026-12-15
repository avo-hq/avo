module Avo
  class BaseApplicationController < ::ActionController::Base
    if defined?(Pundit::Authorization)
      Avo::BaseApplicationController.include Pundit::Authorization
    elsif defined?(Pundit)
      Avo::BaseApplicationController.include Pundit
    end

    include Avo::InitializesAvo
    include Avo::CommonController
    include Avo::ApplicationHelper
    include Avo::UrlHelpers
    include Avo::Concerns::Breadcrumbs
    include Avo::Concerns::FindAssociationField
    include Avo::Concerns::PrivateAccess

    protect_from_forgery with: :exception
    before_action :decode_params
    around_action :set_avo_locale
    around_action :set_force_locale, if: -> { params[:force_locale].present? }
    around_action :set_browser_timezone, if: -> { Avo.configuration.use_browser_timezone }
    around_action :render_action_text_with_main_app, if: -> { defined?(ActionText::Content) }
    before_action :init_app
    before_action :set_active_storage_current_host
    before_action :set_resource_name
    before_action :_authenticate!
    before_action :set_authorization
    before_action :add_initial_breadcrumbs
    before_action :set_view
    before_action :set_sidebar_open
    before_action :set_sidebar_width

    rescue_from Avo::NotAuthorizedError, with: :render_unauthorized
    rescue_from ActiveRecord::RecordInvalid, with: :exception_logger

    helper_method :_current_user, :resources_path, :resource_path, :new_resource_path, :edit_resource_path, :resource_attach_path, :resource_detach_path, :related_resources_path, :turbo_frame_request?, :resource_view_path, :preview_resource_path, :e
    add_flash_types :info, :warning, :success, :error

    def exception_logger(exception)
      respond_to do |format|
        format.html { raise exception }
        format.json {
          render json: {
            errors: (exception.respond_to?(:record) && exception.record.present?) ? exception.record.errors : [],
            message: exception.message,
            traces: exception.backtrace
          }, status: ActionDispatch::ExceptionWrapper.status_code_for_exception(exception.class.name)
        }
      end
    end

    # This is coming from Turbo::Frames::FrameRequest module.
    # Exposing it as public method
    def turbo_frame_request?
      super
    end

    private

    # Get the pluralized resource name for this request
    # Ex: projects, teams, users
    def resource_name
      return params[:resource_name] if params[:resource_name].present?

      return controller_name if controller_name.present?

      begin
        request.path
          .match(/\/?#{Avo.root_path.delete("/")}\/resources\/([a-z1-9\-_]*)\/?/mi)
          .captures
          .first
      rescue
      end
    end

    def related_resource_name
      params[:related_name]
    end

    # Gets the Avo resource for this request based on the request from the `resource_name` "param"
    # Ex: Avo::Resources::Project, Avo::Resources::Team, Avo::Resources::User
    def resource
      resource = Avo.resource_manager.get_resource @resource_name.to_s.camelize.singularize

      return resource if resource.present?

      Avo.resource_manager.get_resource_by_controller_name @resource_name
    end

    def set_resource_name
      @resource_name = resource_name
    end

    def set_related_resource_name
      @related_resource_name = related_resource_name
    end

    def set_resource
      raise Avo::ResourceNotFoundError.new(resource_name) if resource.nil?

      @resource = resource.new(view: resource_view, user: _current_user, params: params)

      set_authorization
    end

    # The view param names the page a panel sits in. A form and its save are no such page, and reading the param there
    # would let the request pick the view that `fields` and each field's options are read with.
    def resource_view
      return action_name if action_name.in?(%w[new edit create update])

      params[:view].presence || action_name
    end

    def detect_fields
      @resource.detect_fields
    end

    def set_related_resource
      # Find the field from the parent resource
      association_field = find_association_field(resource: @resource, association: params[:related_name])
      raise ActiveRecord::RecordNotFound if association_field.nil?

      # Find the resource from the related field
      related_resource = association_field.hydrate(record: @record).resource_class(params)

      raise Avo::MissingResourceError.new(related_resource_name, association_field) if related_resource.nil?
      action_view = action_name.to_sym

      # Get view from params unless actions is index or show or forms...
      # Else, for example for detach action we want the view from params to can fetch the correct fields
      # This logic avoid the following scenario:
      # When a has many field is rendered the action is index and params[:view] is show or edit but we want to
      # keep @view as index for the related_resource
      # Same do not happen with other actions except the list below.
      view = if action_view.in?([:index, :show, :new, :edit, :create])
        action_view
      else
        params[:view].presence || action_view
      end

      @related_resource = related_resource.new(
        params: params,
        view: view,
        user: _current_user,
        record: @related_record
      ).detect_fields
    end

    def set_record
      id = if @resource.model_class.try(:primary_key).is_a?(Array) && params.respond_to?(:extract_value)
        params.extract_value(:id)
      else
        params[:id]
      end

      @record = @resource.find_record(id, query: model_scope, params:)
      @resource.hydrate(record: @record)
    end

    def set_related_record
      association_name = BaseResource.valid_association_name(@record, params[:related_name])
      @related_record = if @field.is_a? Avo::Fields::HasOneField
        @related_authorization.apply_policy(@record.association(association_name).scope).take!
      else
        @related_resource.find_record params[:related_id], query: @related_authorization.apply_policy(@record.send(association_name)), params: params
      end
      @related_resource.hydrate(record: @related_record)
    end

    def model_scope
      # abort @resource.inspect
      @resource.class.find_scope
    end

    # Force actions to have specific view
    unless defined? VIEW_ACTION_MAPPING
      VIEW_ACTION_MAPPING = {
        update: :edit,
        create: :new
      }
    end

    def set_view
      @view = Avo::ViewInquirer.new(VIEW_ACTION_MAPPING[action_name.to_sym] || action_name)
    end

    def set_record_to_fill
      @record_to_fill = if @view.new?
        @resource.new_record
      elsif @view.edit?
        @record
      end

      # If resource.record is nil, most likely the user is creating a new record.
      # In that case, to access resource.record in visible and readonly blocks we hydrate the resource with a new record.
      # TODO: commented this
      @resource.hydrate(record: @record_to_fill) if @resource.record.nil?
    end

    def fill_record
      # We have to skip filling the the record if this is an attach action
      return if is_attach_action?

      @record = @resource.fill_record(@record_to_fill, cast_nullable(model_params), extra_params:, fields: saved_form_fields)
      assign_default_value_to_disabled_fields if @view.create?
    rescue Avo::Fields::BelongsToField::TargetNotFound => error
      @record = @record_to_fill
      error.field_ids.each { |field_id| @record.errors.add(field_id, :invalid) }
    end

    def is_attach_action?
      params[model_param_key].blank? && params[:related_name].present? && params[:fields].present?
    end

    def assign_default_value_to_disabled_fields
      @resource.get_field_definitions.select do |field|
        field.is_disabled? && field.visible? && !field.computed
      end.each do |field|
        # Get the default value from the field default definition
        # If there is no default value specified on the resource, get the value from the record (DB, Callbacks, etc.)
        default_value = field.default || @record.send(field.id)
        field.fill_field @record, field.id, default_value, params
      end
    end

    def authorize_base_action
      class_to_authorize = @record || @resource.model_class

      authorize_action class_to_authorize
    end

    def authorize_action(class_to_authorize, action = nil)
      # Use the provided action or figure it out from the request
      action_to_authorize = action || action_name

      @authorization.set_record(class_to_authorize).authorize_action action_to_authorize.to_sym
    end

    # Records listed through a parent's association field are that field's panel, so they are listed
    # with the panel's resource and policy, or another resource's policy scope would filter them.
    def authorize_via_association(field, resource_class)
      raise ActiveRecord::RecordNotFound if !field || resource_class != (field.use_resource || field.target_resource)
      raise Avo::NotAuthorizedError unless field.authorized?
    end

    def _authenticate!
      instance_eval(&Avo.configuration.authenticate)
      return if performed?

      # `?set_locale=` changes the locale for every user, so only a request the
      # authenticate block let through may store it. Kept here, not in its own
      # callback, so a controller that skips this one cannot store it either.
      locale = available_locale(params[:set_locale])
      Avo.configuration.locale = locale if locale
    end

    # With nowhere to go back to, the refusal renders here: redirecting to the root loops when the
    # home page is the one refused. See other because a fetch keeps DELETE across a 302 and would replay it.
    def render_unauthorized(exception)
      if request.referrer.present? && request.referrer != request.url
        flash[:notice] = t "avo.not_authorized"
        return redirect_to(request.referrer, status: :see_other)
      end

      respond_to do |format|
        format.html do
          Avo.error_manager.add t("avo.not_authorized")
          render html: "", layout: "avo/application", status: :forbidden
        end
        format.any { head :forbidden }
      end
    end

    def set_authorization
      # We need to set @resource_name for the #resource method to work properly
      set_resource_name
      @authorization = if @resource
        @resource.authorization(user: _current_user)
      else
        Services::AuthorizationService.new _current_user
      end
    end

    def mark_container_width(width)
      width = Avo::Configuration.normalize_container_width(width.to_sym)
      raise ArgumentError, "Invalid container width: #{width}. Must be one of #{Avo::Configuration::VALID_CONTAINER_WIDTHS}" unless Avo::Configuration::VALID_CONTAINER_WIDTHS.include?(width)
      @container_size = width.to_s
    end

    def add_initial_breadcrumbs
      instance_eval(&Avo.configuration.initial_breadcrumbs) if Avo.configuration.initial_breadcrumbs.present?
    end

    def model_param_key
      @resource.form_scope
    end

    # Picks the request's locale. `?force_locale=` (set_force_locale, which wraps
    # this) wins over everything, then `?set_locale=` (kept for backward
    # compatibility; once authenticated, _authenticate! also stores it in
    # Avo.configuration.locale for every user until the process restarts), then
    # the viewer's own choice from the locale selector
    # cookie, then the configured default. Unknown locales in either param are
    # ignored: a bad `set_locale` would otherwise be stored globally and make
    # I18n.with_locale raise InvalidLocale on every later request.
    def set_avo_locale(&action)
      locale = Avo.configuration.default_locale

      if params[:set_locale].present?
        Avo.logger.warn "[Avo] `?set_locale=` is deprecated and will be removed in a future version. It changes the locale for every user. Use the locale selector (`config.locale_selector`) or `?force_locale=` instead."
      end

      if (requested_locale = available_locale(params[:set_locale]))
        locale = requested_locale
      elsif (selected_locale = locale_selector_cookie).present?
        locale = selected_locale
      end

      I18n.with_locale(locale, &action)
    end

    # The cookie is user-controlled, so it only counts when it names a locale
    # the selector offers. That list is empty when the selector is disabled.
    def locale_selector_cookie
      value = readable_cookie(Avo::Locales::COOKIE_NAME)
      return if value.blank?

      value if Avo.configuration.locale_selector_locales.include?(value)
    end

    # Temporary set the locale and reverting at the end of the request.
    def set_force_locale(&action)
      locale = available_locale(params[:force_locale])
      return yield if locale.nil?

      I18n.with_locale(locale, &action)
    end

    def available_locale(value)
      value = value.to_s
      value if value.present? && I18n.locale_available?(value)
    end

    # The browser-timezone Stimulus controller mirrors the viewer's IANA zone
    # into a cookie (no HTTP header carries it), so every response renders in
    # the viewer's local zone. `ActiveSupport::TimeZone[]` validates the
    # user-controlled cookie — junk lookups return nil and we fall back to the
    # app zone. The one-shot `timezone_changed` cookie is set right before the
    # controller's Turbo reload, so the reloaded page announces the change once.
    def set_browser_timezone(&action)
      zone = ActiveSupport::TimeZone[cookies["#{Avo::COOKIES_KEY}.browser_timezone"].to_s]
      return yield if zone.nil?

      if cookies.delete("#{Avo::COOKIES_KEY}.timezone_changed").present?
        flash.now[:notice] = t("avo.timezone_changed",
          timezone: zone.tzinfo.name,
          default: "Dates and times are now displayed in your time zone (%{timezone}).")
      end

      Time.use_zone(zone, &action)
    end

    def set_sidebar_open
      value = readable_cookie("#{Avo::COOKIES_KEY}.sidebar.open")
      @sidebar_open = value.blank? || value == "1"
    end

    # Registered after _authenticate! (via set_sidebar_open) so the user-controlled
    # `avo.sidebar.width` cookie is never parsed for an unauthenticated request.
    # #sidebar_width validates the cookie to an Integer|nil (R17); the pre-paint
    # carrier (_sidebar_width_override.html.erb) reads @sidebar_width and emits
    # nothing when it is nil.
    def set_sidebar_width
      @sidebar_width = sidebar_width
    end

    # Action Text renders attachments with the current controller, whose engine router can't build Active Storage
    # URLs ("Can't resolve image into URL"), so render them the way the host app would.
    def render_action_text_with_main_app(&action)
      renderer_class = defined?(::ApplicationController) ? ::ApplicationController : ActionController::Base
      renderer = renderer_class.renderer.new(http_host: request.host_with_port, https: request.ssl?)

      ActionText::Content.with_renderer(renderer, &action)
    end

    # Set the current host for ActiveStorage
    def set_active_storage_current_host
      if defined?(ActiveStorage::Current)
        if Rails::VERSION::MAJOR === 6
          ActiveStorage::Current.host = request.base_url
        elsif Gem::Version.new(Rails.version) >= Gem::Version.new("7.0.0")
          ActiveStorage::Current.url_options = {protocol: request.protocol, host: request.host, port: request.port}
        end
      end
    rescue => exception
      Avo.logger.debug "Failed to set ActiveStorage::Current.url_options, #{exception.inspect}"
    end

    def choose_layout
      if turbo_frame_request?
        "avo/blank"
      else
        "avo/application"
      end
    end

    def raise_404
      raise ActionController::RoutingError.new "No route matches"
    end

    def decode_params
      if params[:return_to].present?
        params[:return_to] = d(params[:return_to])
      end

      # Updates, destroys, detaches and actions redirect to the referrer.
      params.delete(:referrer) unless stays_inside_app?(params[:referrer])
    end

    # An absolute URL on this host is allowed because Avo.root_path builds one for the association row controls.
    def stays_inside_app?(url)
      return false unless url.is_a?(String)

      uri = URI(url)

      if uri.scheme
        uri.scheme.in?(%w[http https]) && uri.host == request.host
      else
        url.start_with?("/") && !url.start_with?("//")
      end
    rescue URI::InvalidURIError
      false
    end
  end
end
