module Avo
  class BaseController < Avo::ApplicationController
    include Avo::Concerns::FiltersSessionHandler
    include Avo::Concerns::SortingSessionHandler
    include Avo::Concerns::AssociationQueryScope
    include Avo::Concerns::SafeCall

    SEARCH_TEXT_MAX_LENGTH = 200

    before_action :set_resource_name
    before_action :set_resource
    before_action :set_record, only: [:show, :edit, :destroy, :update, :preview, :dependents]
    before_action :set_record_to_fill, only: [:new, :edit, :create, :update]
    before_action :detect_fields
    before_action :set_edit_title_and_breadcrumbs, only: [:edit, :update]
    before_action :authorize_record_before_fill, only: [:edit, :update], if: :filling_record?
    # Before the fill, because a field can show or lock itself by the very value being changed
    before_action :set_inline_edit_field, only: [:edit, :update], if: :inline_edit_params
    before_action :fill_record, if: :filling_record?
    # AssociationsController authorizes each of its actions itself, so a new action needs its own check
    before_action :authorize_base_action, except: [:preview, :search, :dependents, :filter_options], if: -> { controller_name != "associations" }
    before_action :set_pagy_locale, only: :index

    before_action :set_modal_params
    layout :choose_layout

    def index
      @page_title = @resource.plural_name

      if @parent_resource.present? && !turbo_frame_request?
        # A good rule of thumb is that the resource name entry (Users) gets just the initials
        # The record name gets initials and avatar
        add_breadcrumb title: @record.class.to_s.pluralize, path: resources_path(resource: @parent_resource), initials: @parent_resource.class.initials, color: @parent_resource.class.color
        add_breadcrumb title: @parent_resource.record_title, path: resource_path(record: @record, resource: @parent_resource), initials: @parent_resource.initials, avatar: @parent_resource.avatar, color: @parent_resource.class.color
      end
      add_breadcrumb title: @resource.plural_name, initials: @resource.class.initials, color: @resource.class.color

      set_applied_filters
      set_index_params
      set_filters
      set_actions
      set_component_for __method__
      set_index_view_loading
      @resource.hydrate(params: params)

      if @index_view_loaded
        set_query
        build_index_query
        apply_pagination
        preload_table_associations

        # Create resources for each record
        # Duplicate the @resource before hydration to avoid @resource keeping last record.
        @resources = @records.map do |record|
          @resource.dup.hydrate(record: record)
        end
      else
        @records = []
        @resources = []
      end

      if resource_search_request?
        respond_to do |format|
          format.turbo_stream do
            has_resources = @resources.present?
            common_args = {
              resources: @resources,
              resource: @resource,
              reflection: @reflection,
              parent_record: @parent_record,
              parent_resource: @parent_resource,
              pagy: @pagy,
              query: @query,
              actions: @actions
            }

            render turbo_stream: [
              turbo_stream.replace(helpers.resource_body_content_id(@resource)) do
                Avo::Current.view_context.render Avo::ResourceListingComponent.new(
                  **common_args,
                  turbo_frame: params[:turbo_frame],
                  index_params: @index_params
                )
              end,
              # used to show/hide the filters button and bar. The class is the whole page's, so a panel's timed reload
              # leaves it as the page drew it.
              unless index_refresh_request? && params[:related_name].present?
                has_resources ? turbo_stream.avo_remove_css_class("body", "index-missing-resources") : turbo_stream.avo_add_css_class("body", "index-missing-resources")
              end
            ].compact
          end
        end
      end
    end

    def show
      @resource.hydrate(
        record: @record,
        view: Avo::ViewInquirer.new(:show),
        user: _current_user,
        params: params
      ).detect_fields
      # A has_one panel shares this action, and stays out like the association tables do
      in_association = controller_name == "associations" || params[:in_association]
      @resource.show_inline_edit_ids = @resource.inline_editable_ids unless in_association

      set_actions

      @page_title = @resource.default_panel_name.to_s

      add_via_breadcrumbs

      add_breadcrumb title: @resource.record_title, path: nil, avatar: @resource.avatar, initials: @resource.initials, color: @resource.class.color,
        data: ({inline_edit_title: true} if @resource.show_inline_edit_ids.present?)
      add_breadcrumb title: I18n.t("avo.details").upcase_first, path: nil

      set_component_for __method__
    end

    def new
      # Record is already hydrated on set_record_to_fill method
      @record = @resource.record
      @resource.hydrate(view: Avo::ViewInquirer.new(:new), user: _current_user)

      set_actions

      @page_title = @resource.default_panel_name.to_s

      add_via_breadcrumbs

      add_breadcrumb title: t("avo.new").humanize

      set_component_for __method__, fallback_view: :edit

      # Called from avo-advanced
      safe_call :handle_reactive_fields
    end

    def create
      # This means that the record has been created through another parent record and we need to attach it somehow.
      if params[:via_record_id].present? && params[:via_belongs_to_resource_class].nil?
        @reflection = if parent_writes_the_link?
          # The rule the panel's button follows, so a request cannot reach an association Rails refuses to write
          via_record&.class&.reflect_on_association(params[:via_relation]).then do |reflection|
            reflection if reflection && BaseResource.link_from_parent?(reflection)
          end
        else
          @record.class.reflect_on_association(params[:via_relation])
        end
      end

      if @reflection.present? && via_panel_allows_create?
        # Figure out what kind of association does the record have with the parent record

        # Fills in the required info for belongs_to and has_many
        # Get the foreign key and set it to the id we received in the params
        if parent_writes_the_link?
          # Set on the parent after the save, when the new record has its key
          @related_record = via_record
        elsif @reflection.is_a?(ActiveRecord::Reflection::BelongsToReflection) || @reflection.is_a?(ActiveRecord::Reflection::HasManyReflection)
          @related_record = via_record

          @record.send(:"#{@reflection.foreign_key}=", @related_record.id)
          # The form sends a polymorphic type of its own, which would pair the parent's id with another model
          @record.send(:"#{@reflection.foreign_type}=", @related_record.class.polymorphic_name) if @reflection.polymorphic?
        elsif @reflection.is_a?(ActiveRecord::Reflection::ThroughReflection) || @reflection.is_a?(ActiveRecord::Reflection::HasAndBelongsToManyReflection)
          @related_record = via_record
          association_name = BaseResource.valid_association_name(@record, params[:via_relation])

          @record.send(association_name) << @related_record
        end

        # `create?` was asked before the record had this parent, so a policy that reads it is asked again
        authorize_base_action
      end

      # record gets instantiated and filled in the fill_record method
      saved = if parent_writes_the_link? && @related_record.present?
        # Both saves stand or fall together. A savepoint of its own keeps that inside a transaction the host opened.
        @record.class.transaction(requires_new: true) { (save_record && save_on_parent) || raise(ActiveRecord::Rollback) }
      else
        save_record
      end
      @resource.hydrate(record: @record, view: Avo::ViewInquirer.new(:new), user: _current_user)

      add_breadcrumb title: @resource.plural_name, path: resources_path(resource: @resource), initials: @resource.class.initials, color: @resource.class.color
      add_breadcrumb title: t("avo.new").humanize, path: nil, avatar: @resource.avatar, initials: @resource.initials, color: @resource.class.color
      set_actions

      set_component_for :edit

      if saved
        create_success_action
      else
        create_fail_action
      end
    end

    def edit
      return render_inline_edit if @inline_edit_field

      set_actions

      set_component_for __method__

      # Called from avo-advanced
      safe_call :handle_reactive_fields
    end

    def update
      # record gets instantiated and filled in the fill_record method
      saved = save_record
      @resource = @resource.hydrate(record: @record, view: Avo::ViewInquirer.new(:edit), user: _current_user)

      if @inline_edit_field
        return saved ? render_inline_edit_success : render_inline_edit(status: unprocessable_status)
      end

      set_actions

      set_component_for :edit

      if saved
        update_success_action
      else
        update_fail_action
      end
    end

    def destroy
      if destroy_model
        destroy_success_action
      else
        destroy_fail_action
      end
    end

    def preview
      @authorized = @authorization.set_record(@record || @resource.model_class).authorize_action :preview, raise_exception: false

      if @authorized
        @resource.hydrate(record: @record, view: Avo::ViewInquirer.new(:show), user: _current_user, params: params)

        @preview_fields = @resource.get_preview_fields
      end

      render layout: params[:turbo_frame].blank?
    end

    # The delete confirmation asks for this when it opens, so it answers only to users who may destroy the record.
    def dependents
      authorize_action @record, :destroy

      summary = Avo::Services::DependentsService.new(@record).summary
      render json: {message: summary && t("avo.destroy_also_deletes", records: summary)}
    end

    # The options of a searchable filter that looks them up as the user types. They answer whoever may open the index.
    def filter_options
      authorize_action @resource.model_class, :index

      render_filter_options
    end

    def search
      # Do not remove this method, it is implemented on avo-advanced_search
      # Just a placeholder to avoid:
      # The search action could not be found for the :authorize_base_action
      # callback on Avo::UsersController, but it is listed in the controller's
      # :except option.
      # Raising for missing callback actions is a new default in Rails 7.1, if you'd
      # like to turn this off you can delete the option from the environment configurations
      # or set `config.action_controller.raise_on_missing_callback_actions` to `false`.
    end

    private

    def render_filter_options
      @resource.hydrate(view: Avo::ViewInquirer.new(:index))
      query = params[:q] = params[:q].to_s.first(SEARCH_TEXT_MAX_LENGTH)
      choices = params[:dynamic] ? safe_call(:dynamic_filter_choices, query:) : filter_choices(query)

      choices ? render(json: choices) : head(:not_found)
    end

    def filter_choices(query)
      set_filters

      filter = @filters.find { |filter| filter.try(:server_search?) && filter.class.to_param == params[:filter_id] }
      filter&.choices(filter.search_options(query))
    end

    # `authorize_base_action` runs after filling, so a policy can check the submitted values. An existing
    # record is also authorized as loaded, or submitting a new owner would make it pass an owner-only policy.
    def authorize_record_before_fill
      authorize_action @record
    end

    def filling_record?
      action_name.in?(["create", "update"]) || params["react_on"].present?
    end

    def unprocessable_status
      # :unprocessable_content was added in Rails 7.1
      # Use it when available, fall back to :unprocessable_entity for older versions
      (Rails.version.to_f >= 7.1) ? :unprocessable_content : :unprocessable_entity
    end

    def save_record
      # Saving runs the validations, which would clear an error that filling the record left on it
      return false if @record.errors.any?

      perform_action_and_record_errors do
        save_record_action
      end
    end

    def save_record_action
      @resource.save_record(@record)
    end

    def destroy_model
      perform_action_and_record_errors do
        destroy_record_action
      end
    end

    def destroy_record_action
      @resource.destroy_record(@record)
    end

    def perform_action_and_record_errors(&block)
      begin
        succeeded = block.call
      rescue ActiveRecord::RecordInvalid => error
        log_error error

        # Do nothing as the record errors are already being displayed
        # On associations controller add errors from join record to record
        if controller_name == "associations"
          @record.errors.add(:base, error.message)
        end
      rescue => exception
        log_error exception

        # In case there's an error somewhere else than the record
        # Example: When you save a license that should create a user for it and creating that user throws and error.
        # Example: When you Try to delete a record and has a foreign key constraint.
        @record.errors.add(:base, exception.message)
        @backtrace = exception.backtrace
      end

      # This method only needs to return true or false to indicate if the action was successful
      @record.errors.any? ? false : succeeded
    end

    def log_error(error)
      return if Rails.env.production?

      Rails.logger.error error
      Rails.logger.error error.backtrace.join("\n")
    end

    def model_params
      # A lone input can send nothing at all, like a radio group left unchosen
      submitted = @inline_edit_field ? params.fetch(model_param_key, {}) : params.require(model_param_key)
      request_params = submitted.permit(permitted_params)

      if @resource.devise_password_optional && request_params[:password].blank? && request_params[:password_confirmation].blank?
        request_params.delete(:password_confirmation)
        request_params.delete(:password)
      end

      request_params
    end

    def permitted_params
      # An inline edit shows one field, so it saves no other. By id, because the saved form declares its own copy of it.
      if @inline_edit_field
        return saved_form_fields.select { |field| field.id == @inline_edit_field.id }.map(&:to_permitted_param).concat(extra_params)
      end

      saved_form_fields
        .map(&:to_permitted_param)
        .concat(extra_params)
        .push(saved_form.safe_call(:nested_params))
        .uniq
    end

    # The fields the saved form shows, as the request's resource declares them, so the save writes a param through the
    # declaration the form showed. The k-th declaration of an id on one resource is the k-th on the other.
    def saved_form_fields
      @saved_form_fields ||= begin
        hidden = saved_form.fields_hidden_on_form
        # Only an Edit form's proof names a record: a create given `?id=`, or a New form refreshing at `/new`, has none
        rendered = saved_form.rendered_params(params[:avo_rendered_fields], (params[:id] if @view.edit?))

        declared = saved_form.get_field_definitions.group_by(&:id)
        @resource.get_field_definitions.select do |field|
          shown = declared[field.id]&.shift
          shown&.updatable && (hidden.exclude?(shown) || rendered.include?(shown.to_permitted_param.to_s))
        end
      end
    end

    # The resource as the form being saved showed it: a copy on that form's view, read before the record is filled.
    # A create has no form record to read, so it gets a new one with the New form's default values.
    def saved_form
      @saved_form ||= begin
        record = @view.new? ? @resource.new_record : @record
        @resource.dup.tap { |form| form.view = @view }.detect_fields.hydrate(record: record)
      end
    end

    def extra_params
      @resource.class.extra_params || []
    end

    def cast_nullable(params)
      fields = @resource.get_field_definitions

      nullable_fields = fields
        .filter do |field|
          field.nullable
        end
        .map do |field|
          [field.id, field.null_values]
        end
        .to_h

      params.each do |key, value|
        nullable_values = nullable_fields[key.to_sym]

        if nullable_values.present? && value.in?(nullable_values)
          params[key] = nil
        end
      end

      params
    end

    def set_index_params
      @index_params = {}

      set_pagination_params
      set_sorting_params

      if @resource.available_view_types.exclude? @resource.view_type.to_sym
        raise "View type '#{@resource.view_type}' is unavailable for #{@resource.class}."
      end
    end

    def set_index_view_loading
      supports_lazy_loading = @component == Avo::Views::ResourceIndexComponent
      @index_view_frame = @resource.index_view_frame if @resource.index_view_lazy_loading? && @parent_resource.blank? && supports_lazy_loading
      @index_view_loaded = @index_view_frame.blank? ||
        request.headers["Turbo-Frame"] == @index_view_frame ||
        resource_search_request?

      params[:turbo_frame] ||= @index_view_frame if @index_view_frame.present? && @index_view_loaded
    end

    def resource_search_request?
      request.headers["X-Search-Request"] == "resource-search-controller"
    end

    # Sent by `index_refresh_every`'s timed reloads, and read by avo-audit_logging so they aren't logged as visits.
    def index_refresh_request?
      request.headers["X-Index-Refresh"].present?
    end

    def set_sorting_params
      restore_sorting

      @index_params[:sort_by] = params[:sort_by] || @resource.sort_by_param
      @index_params[:sort_direction] = params[:sort_direction] || @resource.default_sort_direction
    end

    def set_filters
      filters = @resource.get_filters.map { |filter| filter[:class].new arguments: filter[:arguments] }
      assert_unique_filter_searches!(filters)

      @filters = filters.select do |filter|
        filter.visible_in_view(resource: @resource, parent_resource: @parent_resource)
      end
    end

    # A search finds its filter by `to_param`, so of two filters sharing one, the first would answer for both.
    # Hidden filters count too, or only some users would see the error.
    def assert_unique_filter_searches!(filters)
      searched = filters.select { |filter| filter.try(:server_search?) }.map(&:class).uniq
      name, clashing = searched.group_by(&:to_param).find { |_name, classes| classes.many? }
      return unless name

      raise "Duplicate filter params on #{@resource.class}: #{name.inspect} <- #{clashing.join(", ")}. " \
        "Override `self.to_param` on one of them."
    end

    def set_actions
      # Index actions run on the selected rows. In a has_many panel @record is the
      # parent record, and passing it would keep every action enabled with no row selected.
      record = @record unless @view.index?

      @actions = @resource
        .get_actions
        .map do |action_bag|
          action_bag[:class].new(record:, resource: @resource, view: @view, parent_record: @parent_record, parent_resource: @parent_resource, **action_bag.except(:class))
        end
        .select do |action|
          action.is_a?(DividerComponent) || action.visible_in_view(parent_resource: @parent_resource)
        end
    end

    def set_applied_filters
      reset_filters if params[:reset_filter]

      fetched_filters = fetch_filters
      @current_encoded_filters = fetched_filters unless fetched_filters.is_a?(ActionController::Parameters)

      # Return if there are no filters or if the filters are actually ActionController::Parameters (used by dynamic filters)
      return @applied_filters = {} if fetched_filters.blank? || fetched_filters.is_a?(ActionController::Parameters)

      @applied_filters = Avo::Filters::BaseFilter.decode_filters(fetched_filters)

      # Some filters react to others and will have to be merged into this
      @applied_filters = @applied_filters.merge reactive_filters
    end

    def reactive_filters
      filter_reactions = {}

      # Go through all filters
      @resource.get_filters
        .select do |filter|
          filter[:class].method_defined?(:react, false)
        end
        .each do |filter|
          # Run the react method if it's present
          reaction = filter[:class].new(arguments: filter[:arguments]).react

          next if reaction.nil?

          filter_reactions[filter[:class].to_s] = reaction
        end

      filter_reactions
    end

    # Get the default state of the filters and override with the user applied filters
    def filters_to_be_applied
      Avo::Filters::BasicFilters.to_be_applied(resource: @resource, applied_filters: @applied_filters)
    end

    def set_edit_title_and_breadcrumbs
      @resource = @resource.hydrate(record: @record, view: Avo::ViewInquirer.new(:edit), user: _current_user)
      @page_title = @resource.default_panel_name.to_s

      add_via_breadcrumbs

      # Keep the record's crumb pointing through the same parent.
      last_crumb_args = if via_resource.present?
        {via_resource_class: via_resource.class.to_s, via_record_id: via_resource.record_param}
      else
        {}
      end

      add_breadcrumb title: @resource.record_title, path: resource_path(record: @resource.record, resource: @resource, **last_crumb_args), avatar: @resource.avatar, initials: @resource.initials, color: @resource.class.color
      add_breadcrumb title: t("avo.edit").humanize
    end

    def create_success_action
      if params[:via_belongs_to_resource_class].present?
        respond_to do |format|
          format.turbo_stream do
            modal_frame_id = helpers.current_modal_frame_id || Avo::MODAL_FRAME_ID.to_s

            render turbo_stream: [
              turbo_stream.update(modal_frame_id, ""),
              turbo_stream.avo_update_belongs_to(
                relation_name: params[:via_relation],
                target_name: params[:via_belongs_to_target_name],
                frame_id: modal_frame_id,
                target_record_id: @record.to_param,
                target_resource_label: @resource.record_title,
                target_resource_class: @record.class.name
              )
            ]
          end
        end
        return
      end

      respond_to do |format|
        format.html { redirect_to after_create_path, flash: {success: create_success_message} }
      end
    end

    def create_fail_action
      flash.now[:error] = create_fail_message

      respond_to do |format|
        format.html { render :new, status: unprocessable_status }
        format.turbo_stream { render "create_fail_action" }
      end
    end

    def create_success_message
      "#{@resource.name} #{t("avo.was_successfully_created")}."
    end

    def create_fail_message
      t "avo.you_missed_something_check_form"
    end

    def after_create_path
      # If this is an associated record return to the association show page
      if is_associated_record?
        return resource_view_path(resource: via_resource_class, resource_id: params[:via_record_id])
      end

      redirect_path_from_resource_option(:after_create_path) || resource_view_response_path
    end

    def update_success_action
      respond_to do |format|
        format.html { redirect_to after_update_path, flash: {success: update_success_message} }
      end
    end

    def update_fail_action
      flash.now[:error] = update_fail_message

      respond_to do |format|
        format.html { render :edit, status: unprocessable_status }
        format.turbo_stream { render "update_fail_action" }
      end
    end

    def inline_edit_params
      @inline_edit_params ||= params.slice(:inline_edit).permit(inline_edit: [:field, :view, :copy, :copies, :stacked, :index, :checked, columns: []])[:inline_edit]
    end

    def set_inline_edit_field
      @inline_edit_field = @resource.inline_editable_fields.find { |field| field.id.to_s == inline_edit_params[:field] }

      # With a body, because Turbo ignores an empty response and the page would never learn that its table is stale
      render html: t("avo.not_authorized"), status: :not_found if @inline_edit_field.nil?
    end

    def render_inline_edit(status: :ok)
      render template: "avo/base/inline_edit", formats: [:html], status:
    end

    def render_inline_edit_success
      on_show = inline_edit_params[:view] == "show"

      # A new slug outdates the page's address and links, and a field declared more or fewer times outdates its rows
      if on_show && (params[:id] != @record.to_param.to_s || inline_edit_params[:copies].to_i != inline_edit_show_copies.size)
        flash[:success] = update_success_message
        return render turbo_stream: turbo_stream.avo_redirect_to(resource_path(resource: @resource, record: @record), turbo_action: :replace)
      end

      flash.now[:success] = update_success_message
      page_streams = on_show ? inline_edit_show_streams : [inline_edit_row_stream]

      render turbo_stream: [*page_streams, turbo_stream.avo_flash_alerts]
    end

    # The resource as the page shows it after the save, which can change the fields it declares.
    def inline_edit_show_resource
      @inline_edit_show_resource ||= @resource.class.new(record: @record, view: Avo::ViewInquirer.new(:show), user: _current_user, params:).detect_fields
    end

    def inline_edit_show_copies
      inline_edit_show_resource.only_fields.select { |field| field.id == @inline_edit_field.id }
    end

    # Updates every row the field has on the page, and the title, which can come from the field.
    def inline_edit_show_streams
      resource = inline_edit_show_resource
      resource.show_inline_edit_ids = resource.inline_editable_ids
      visible_fields = resource.visible_fields

      rows = inline_edit_show_copies.each_with_index.flat_map do |field, copy|
        row = ".inline-edit-row[data-field-id='#{field.id}'][data-inline-edit-copy='#{copy}']"

        visible_fields.include?(field) ? inline_edit_show_row_streams(resource, field, row) : turbo_stream.remove_all(row)
      end

      [turbo_stream.update_all("[data-inline-edit-title]", html: ERB::Util.html_escape(resource.record_title)), *rows]
    end

    # A sidebar stacks its rows, and only the page knows which rows are in one.
    def inline_edit_show_row_streams(resource, field, row)
      {":not" => {}, ":is" => {stacked: true}}.map do |place, layout|
        component = Avo::Items::SwitcherComponent.new(resource:, view: resource.view, item: field, index: 0, field_component_extra_args: layout)

        turbo_stream.replace_all("#{row}#{place}(.resource-sidebar-component *)", component)
      end
    end

    # Rebuilds the row as the index does: found through the index query, which can select columns the edit page's record
    # lacks, and under the scope that picked its columns. `params[:id]`, because the edit can change the record's slug.
    def inline_edit_row_stream
      component = @resource.resolve_component(Avo::Index::TableRowComponent)
      row_id = "#{component.name.underscore}_#{params[:id]}"

      @view = Avo::ViewInquirer.new(:index)
      @resource = @resource.class.new(view: @view, user: _current_user, params: params).detect_fields
      @query = @resource.class.query_scope(index_params: {})
      record = find_in_index_query
      return turbo_stream.remove(row_id) if record.nil?

      safe_call :set_and_apply_scopes
      set_actions
      @resource.hydrate(record: record)
      fields = @resource.get_fields(only_root: true)

      turbo_stream.replace(row_id, component.new(
        resource: @resource,
        fields: fields,
        header_fields: inline_edit_params[:columns].presence || fields.map(&:table_header_label),
        actions: @actions,
        index: inline_edit_params[:index].presence&.to_i,
        row_selector_checked: inline_edit_params[:checked] == "true",
        inline_edit_focus: inline_edit_params[:field]
      ))
    end

    # By primary key, because a resource's own finder can ignore the query it is handed. Array and HTTP resources have no
    # query to ask, only the page they were given.
    def find_in_index_query
      return @record unless @query.respond_to?(:where)

      @query.where(@record.class.primary_key => [@record.id]).take
    end

    def update_success_message
      "#{@resource.name} #{t("avo.was_successfully_updated")}."
    end

    def update_fail_message
      t "avo.you_missed_something_check_form"
    end

    def after_update_path
      # The `return_to` param takes precedence over anything else.
      return params[:return_to] if params[:return_to].present?
      return params[:referrer] if params[:referrer].present?

      redirect_path_from_resource_option(:after_update_path) || resource_view_response_path
    end

    # Requires a different/special name, otherwise, in some places, this can be called instead helpers.resource_view_path
    def resource_view_response_path
      helpers.resource_view_path(record: @record, resource: @resource)
    end

    def destroy_success_action
      flash[:notice] = destroy_success_message

      respond_to do |format|
        if params[:turbo_frame]
          format.turbo_stream do
            # The parent page can show values derived from the association, like a counter, that a frame reload misses.
            render turbo_stream: params[:refresh_on_destroy] ? turbo_stream.avo_turbo_reload : reload_frame_turbo_streams
          end
        else
          format.html { redirect_to after_destroy_path }
        end
      end
    end

    def destroy_fail_action
      flash[:error] = destroy_fail_message

      respond_to do |format|
        format.turbo_stream { render turbo_stream: turbo_stream.avo_flash_alerts }
      end
    end

    def destroy_success_message
      t("avo.resource_destroyed", attachment_class: @attachment_class)
    end

    def destroy_fail_message
      errors = @record.errors.full_messages
      errors.present? ? errors.join(". ") : t("avo.failed")
    end

    def after_destroy_path
      params[:referrer] || resources_path(resource: @resource, turbo_frame: params[:turbo_frame], view_type: params[:view_type])
    end

    def redirect_path_from_resource_option(action = :after_update_path)
      return nil if @resource.class.send(action).blank?

      extra_args = {}
      if params[:return_to].present?
        extra_args[:return_to] = e(params[:return_to])
      end

      if @resource.class.send(action) == :index
        resources_path(resource: @resource, **extra_args)
      elsif @resource.class.send(action) == :edit || Avo.configuration.resource_default_view.edit?
        edit_resource_path(resource: @resource, record: @resource.record, **extra_args)
      else
        resource_path(record: @record, resource: @resource, **extra_args)
      end
    end

    def is_associated_record?
      params[:via_relation_class].present? && params[:via_record_id].present?
    end

    # Set pagy locale from params or from avo configuration, if both nil locale = "en"
    def set_pagy_locale
      @pagy_locale = locale.to_s
      Pagy::I18n.locale = @pagy_locale if defined?(Pagy::I18n) && Pagy::I18n.respond_to?(:locale=)
    end

    def pagy_query
      @query
    end

    # Set the view component for the current view
    # It will try to use the custom component if it's set, otherwise it will use the default one
    def set_component_for(view, fallback_view: nil)
      default_component = "Avo::Views::Resource#{(fallback_view || view).to_s.classify}Component"

      # Search for the custom component by key and by class name:
      custom_component = @resource.custom_components.dig(:"resource_#{view}_component") ||
        @resource.custom_components.dig(default_component)

      # If the component is not set, use the default one
      return @component = default_component.constantize if custom_component.nil?

      # If the component is set, try to use it
      @component = custom_component.to_s.safe_constantize

      # If the component is not found, raise an error
      if @component.nil?
        raise "The component '#{custom_component}' was not found.\n" \
        "That component was fetched from 'self.components' option inside '#{@resource.class}' resource."
      end
    end

    def apply_pagination
      # Set `trim_extra` to false in associations so the first page has the `page=1` param assigned
      @pagy, @records = @resource.apply_pagination(index_params: @index_params, query: pagy_query, trim_extra: @related_resource.blank?)
    end

    def build_index_query
      # Eager load the associations
      if @resource.includes.present?
        @query = @query.includes(*@resource.includes)
      end

      # Apply the search query if configured on the resource
      apply_search

      # Eager load attachments
      if @resource.attachments.present?
        @resource.attachments.each do |attachment|
          @query = @query.send(:"with_attached_#{attachment}")
        end
      end

      apply_sorting if @index_params[:sort_by]

      # Apply filters to the current query
      apply_index_filters
      safe_call :set_and_apply_scopes
      safe_call :apply_dynamic_filters

      @query
    end

    # Tags, file and files fields read an association, so each table row would query its own. `preload`, as taggings
    # and attachments are polymorphic and `includes` could become a JOIN. Computed fields and array columns have none.
    def preload_table_associations
      return unless @resource.view_type.table? && @query.respond_to?(:preload)

      fields = @resource.only_fields(only_root: true)
      associations = fields.filter_map do |field|
        next unless field.is_a?(Avo::Fields::TagsField) && !field.computed && field.visible_in_view?(view: @resource.view)

        reflection = @resource.model_class.reflect_on_association(field.attribute_id)
        next if reflection.nil?

        scope = reflection.scope
        # A preload reorders tags sorted on the join table (acts_as_ordered_taggable_on) and refuses instance scopes.
        next if scope && (scope.arity.nonzero? || reflection.klass.unscoped.instance_exec(&scope).order_values.any?)

        field.attribute_id.to_sym
      end

      # A file cell reads its attachment and blob, a files cell only counts its attachments.
      associations += fields.filter_map do |field|
        next unless field.is_a?(Avo::Fields::FileField) || field.is_a?(Avo::Fields::FilesField)
        next if field.computed || !field.visible_in_view?(view: @resource.view)

        attachment = @resource.model_class.reflect_on_attachment(field.attribute_id)
        next if attachment.nil? || Array.wrap(@resource.attachments).map(&:to_sym).include?(attachment.name)

        (attachment.macro == :has_one_attached) ? {"#{attachment.name}_attachment": :blob} : :"#{attachment.name}_attachments"
      end

      included = Array.wrap(@resource.includes).flatten.flat_map { |entry| entry.is_a?(Hash) ? entry.keys : entry }.map(&:to_sym)
      associations.reject! { |association| included.include?(association.is_a?(Hash) ? association.keys.first : association) }
      return if associations.empty?

      # The page only: @query is also the select-all query actions run on. Countless pagination returns an Array.
      if @records.is_a?(ActiveRecord::Relation)
        @records = @records.preload(*associations)
      elsif ActiveRecord.version >= Gem::Version.new("7.0")
        ActiveRecord::Associations::Preloader.new(records: @records, associations:).call
      else
        ActiveRecord::Associations::Preloader.new.preload(@records, associations)
      end
    end

    def apply_sorting
      # Ordering needs a model query. A plain array can't take it, and an HTTP loader sorts on the remote API.
      return unless @query.respond_to?(:unscope)

      sort_by = @index_params[:sort_by].to_s.to_sym
      if sort_by != :created_at
        @query = @query.unscope(:order)
      end

      # Verify that sort_by param actually is bonded to a field.
      field = @resource.get_field(sort_by)

      # Check if the sortable field option is a proc and if there is a need to do a custom sort
      @query = if field.present? && field.sortable.is_a?(Proc)
        Avo::ExecutionContext.new(target: field.sortable, query: @query, direction: sanitized_sort_direction).handle
      # sort_by can come from the URL, so without a field only created_at and the resource's own default are allowed.
      elsif (field.present? || [:created_at, @resource.sort_by_param&.to_sym].include?(sort_by)) && sanitized_sort_direction
        @query.order("#{@resource.model_class.table_name}.#{sort_by} #{sanitized_sort_direction}")
      # Transform Model to ActiveRecord::Relation because Avo expects one.
      else
        @query.where("1=1")
      end
    end

    # Sanitize sort_direction param
    def sanitized_sort_direction
      @sanitized_sort_direction ||= @index_params[:sort_direction].presence_in(["asc", :asc, "desc", :desc])
    end

    def reload_frame_turbo_streams
      [
        turbo_stream.avo_turbo_frame_reload(params[:turbo_frame]),
        turbo_stream.avo_flash_alerts
      ]
    end

    def set_pagination_params
      if Avo.configuration.persist?(:pagination)
        # avo-resources-user.page and avo-resources-user.per_page
        page_key = "#{@resource.class.to_s.parameterize}.page"
        per_page_key = "#{@resource.class.to_s.parameterize}.per_page"

        # Only a choice goes into the session; a plain visit must not grow the cookie or overwrite one.
        session[page_key] = positive_integer_or(params[:page], 1) if params[:page].present?
        session[per_page_key] = per_page_or(params[:per_page], Avo.configuration.per_page) if params[:per_page].present?

        @index_params[:page] = positive_integer_or(session[page_key], 1)
        @index_params[:per_page] = per_page_or(session[per_page_key], Avo.configuration.per_page)

        return
      end

      @index_params[:page] = positive_integer_or(params[:page], 1)
      @index_params[:per_page] = per_page_or(params[:per_page].presence || cookies[:per_page], Avo.configuration.per_page)

      # If the request includes the 'per_page' parameter, save its value to the cookies
      cookies[:per_page] = @index_params[:per_page] if params[:per_page].present?
    end

    # Pagy raises on anything that is not a positive integer, so fall back when the value is not one.
    def positive_integer_or(value, fallback)
      value = value.to_s.to_i
      value.positive? ? value : fallback
    end

    # The picker's largest option is the ceiling, because a larger per_page loads a whole table in one request.
    def per_page_or(value, fallback)
      largest = [*Avo.configuration.per_page_steps, Avo.configuration.per_page, fallback].map(&:to_i).max
      value = value.to_s.to_i

      value.positive? ? [value, largest].min : fallback
    end

    # Spins up the index query unless one is predefined. AssociationsController overrides it to start from the parent record.
    # `base_index_query` is association-aware so the charts controller can reuse the same starting point.
    def set_query
      @query ||= base_index_query
    end

    # Returns the starting ActiveRecord relation for an index-style query,
    # association-aware based on request params. Used by both the regular
    # index view and the summarizable distribution chart so the two paths
    # share one source of truth.
    def base_index_query
      if associated_summary?
        build_association_scope_from_params(resource: @resource, authorization: @resource.authorization(user: _current_user))
      else
        @resource.class.query_scope(index_params: @index_params)
      end
    end

    # The parent resource and record the current record is reached through, from the `via_*` params.
    # e.g. a comment created from a post's has_many panel, or a project edited from a user's page.
    # Memoized in `@via_resource` and `@via_record` so a custom controller can read them after calling `super`.
    def via_resource
      set_via_resource_and_record
      @via_resource
    end

    def via_record
      set_via_resource_and_record
      @via_record
    end

    def set_via_resource_and_record
      return if defined?(@via_record)

      @via_resource = @via_record = nil
      return if via_resource_class.nil? || params[:via_record_id].blank?

      @via_record = via_resource_class.find_record(params[:via_record_id], params: params)
      @via_resource = via_resource_class.new(record: @via_record)
    end

    # The `via_*` params are the client's, so they attach the record only when the parent's resource has a panel
    # that lists this resource over the same association and the user may create from it. Else the form decides.
    def via_panel_allows_create?
      return false if via_record.nil?

      # A resource can declare a panel for one view only, and the panel sits on the parent's show or edit page
      %w[show edit].any? do |view|
        parent_resource = via_resource_class.new(record: via_record, view:, user: _current_user).detect_fields

        panel_fields(parent_resource.items).any? do |field|
          # Raw items know neither the parent nor the user that the policy and `visible:` are asked about
          field.hydrate(resource: parent_resource, user: _current_user, view:, record: via_record)

          parent_reflection = via_record.class.reflect_on_association(field.association_name)
          next false unless parent_reflection.present? && same_association?(parent_reflection)

          # A has_one panel's link goes to the model's own resource, the others to the resource the panel lists
          listed_resource = (field.use_resource unless field.is_a?(Avo::Fields::HasOneField)) ||
            Avo.resource_manager.get_resource_by_model_class(parent_reflection.klass)

          listed_resource == @resource.class && field.authorized? && create_through_authorized?(parent_resource, field)
        end
      end
    end

    # A has_one field can show a belongs_to, whose key sits on the parent, and a panel over a join model keeps its keys
    # on the join record. The new record holds neither, so it is linked by setting it on the parent.
    def parent_writes_the_link?
      params[:via_association_type].in?(%w[belongs_to has_one_through has_many_through has_and_belongs_to_many])
    end

    def save_on_parent
      if @reflection.collection?
        @related_record.public_send(@reflection.name) << @record
      else
        @related_record.update!(@reflection.name => @record)
        save_join_record!(@related_record.public_send(@reflection.through_reflection.name)) if @reflection.through_reflection?
      end
      true
    rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotSaved => error
      # A callback that stops a save leaves its reason on the exception, not on the record
      (error.record.errors.full_messages.presence || [error.message]).each { |message| @record.errors.add(:base, message) }
      false
    end

    # Rails writes a singular through's join record with `create` or `update`, which leave it unsaved instead of
    # raising. Saving it again raises the reason, and skips a record that was written.
    def save_join_record!(join_record)
      join_record.save! if join_record.new_record? || join_record.has_changes_to_save?
    end

    def panel_fields(items)
      items.flat_map { |item| item.is_a?(Avo::Fields::FrameBaseField) ? item : panel_fields(Array(item.try(:items))) }
    end

    # A panel and the request name one association when both ends share its foreign key and type column. Over a
    # join table the request decides which rows are written, so there it has to be the panel's own link.
    def same_association?(parent_reflection)
      return parent_reflection == @reflection if parent_writes_the_link?

      joined = ->(side) { side.through_reflection? || side.is_a?(ActiveRecord::Reflection::HasAndBelongsToManyReflection) }

      if joined.call(parent_reflection)
        # A has_one over a join is linked on the parent's side alone, so the child's side links collections only
        parent_reflection.collection? &&
          params[:via_relation].to_s == (parent_reflection.inverse_of&.name || via_resource_class.route_key).to_s
      else
        !joined.call(@reflection) && [parent_reflection.foreign_key, parent_reflection.type].map(&:to_s) ==
          [@reflection.foreign_key, (@reflection.foreign_type if @reflection.polymorphic?)].map(&:to_s)
      end
    end

    # Mirrors the "Create new" button. A has_one panel shows it only while visible and empty, and asks the policy by
    # the field's id.
    def create_through_authorized?(parent_resource, field)
      has_one = field.is_a?(Avo::Fields::HasOneField)
      return false if has_one && (!field.visible? || via_record.public_send(field.association_name).present?)
      return true unless Avo.configuration.authorization_enabled?

      service = parent_resource.authorization(user: _current_user)
      method_name = :"create_#{has_one ? field.id : field.association_name}?"

      if service.has_method?(method_name, raise_exception: false)
        service.authorize_action(method_name, record: via_record, raise_exception: false)
      else
        !Avo.configuration.explicit_authorization
      end
    end

    # `via_resource_class` names the parent resource exactly, while `via_relation_class` only names its model,
    # which is ambiguous when several resources share one model. So the model is the fallback.
    def via_resource_class
      if params[:via_resource_class].present?
        Avo.resource_manager.get_resource(params[:via_resource_class])
      elsif params[:via_relation_class].present?
        Avo.resource_manager.get_resource_by_model_class(params[:via_relation_class])
      end
    end

    def add_via_breadcrumbs
      if via_resource.present?
        add_breadcrumb title: via_resource.plural_name, path: resources_path(resource: via_resource), initials: via_resource.class.initials, color: via_resource.class.color
        add_breadcrumb title: via_resource.record_title, path: resource_path(record: via_record, resource: via_resource), avatar: via_resource.avatar, initials: via_resource.initials, color: via_resource.class.color

        add_breadcrumb title: @resource.plural_name, path: nil, initials: @resource.class.initials, color: @resource.class.color
      else
        add_breadcrumb title: @resource.plural_name, path: resources_path(resource: @resource), initials: @resource.class.initials, color: @resource.class.color
      end
    end

    def associated_summary?
      params[:via_record_id].present? && params[:via_resource_class].present? && (params[:association_name].present? || params[:related_name].present?)
    end

    def association_query_scope(
      parent_resource:,
      parent_record:,
      association_name:,
      authorization:,
      resource:,
      field_association_name: association_name
    )
      valid_association_name =
        BaseResource.valid_association_name(parent_record, association_name)
      association_field =
        find_association_field(
          resource: parent_resource,
          association: field_association_name
        )

      query =
        authorization.apply_policy(parent_record.send(valid_association_name))

      if association_field&.scope.present?
        query =
          Avo::ExecutionContext.new(
            target: association_field.scope,
            query: query,
            parent: parent_record,
            resource: resource,
            parent_resource: parent_resource
          ).handle
      end

      query
    end

    def apply_index_filters
      filters_to_be_applied.each do |filter_class, filter_value|
        @query = filter_class.safe_constantize.new(
          arguments: @resource.get_filter_arguments(filter_class)
        ).apply_query request, @query, filter_value
      end
    end

    def apply_search
      return if @resource.class.search_query.nil? || !params[:q].is_a?(String)

      # Search procs often run LIKE on several columns, so a very long text costs seconds on a big table.
      params[:q] = params[:q].first(SEARCH_TEXT_MAX_LENGTH)

      @query = Avo::ExecutionContext.new(
        target: @resource.class.search_query,
        params: params,
        q: params[:q].strip,
        query: @query
      ).handle
    end

    def choose_layout
      if params[:modal_layout].present?
        "avo/modal"
      elsif turbo_frame_request?
        # The browser keeps only the requested frame, so the page layout around it is thrown away.
        "avo/blank"
      else
        "avo/application"
      end
    end

    def set_modal_params
      return unless params[:modal_layout].present?

      @modal_width = params[:modal_width] || "4xl"
      @modal_height = params[:modal_height] || "4xl"
      @wrapper_class = params[:wrapper_class] || ""
    end
  end
end
