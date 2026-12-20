# frozen_string_literal: true

class Avo::Views::ResourceIndexComponent < Avo::ResourceComponent
  include Avo::ResourcesHelper
  include Avo::ApplicationHelper

  prop :resource
  prop :resources
  prop :records, default: [].freeze
  prop :pagy
  prop :index_params, default: {}.freeze
  prop :filters, default: [].freeze
  prop :actions, default: [].freeze
  prop :reflection
  prop :turbo_frame, default: ""
  prop :parent_record
  prop :parent_resource
  prop :applied_filters, default: {}.freeze
  prop :query, reader: :public
  prop :scopes, reader: :public

  # An array field's panel has a parent and no reflection, and its field titles it like any other panel.
  def title
    return name if @parent_resource.present? && field.present?
    return reflection_resource.plural_name if @reflection.present?

    @resource.plural_name
  end

  # The Create button is dependent on the new? policy method.
  # The create? should be called only when the user clicks the Save button so the developers gets access to the params from the form.
  def can_see_the_create_button?
    return false if @resource.read_only_array?

    return create_links_the_record? && authorize_association_for(:create) if @reflection.present?

    @resource.authorization.authorize_action(:new, raise_exception: false)
  end

  def can_attach?
    reflection_class = if @reflection.is_a?(::ActiveRecord::Reflection::ThroughReflection)
      @reflection.through_reflection.class
    else
      @reflection.class
    end

    return false unless reflection_class.in? [
      ActiveRecord::Reflection::HasManyReflection,
      ActiveRecord::Reflection::HasAndBelongsToManyReflection
    ]
    # Attach adds the record on the parent, which Rails refuses for a through it cannot write
    return false if @reflection.is_a?(ActiveRecord::Reflection::ThroughReflection) && !Avo::BaseResource.link_from_parent?(@reflection)

    authorize_association_for(:attach)
  end

  def create_path
    args = {}

    if @reflection.present?
      args = {
        via_resource_class: @parent_resource.class,
        via_relation_class: reflection_model_class,
        via_record_id: @parent_record.to_param
      }

      if Avo::BaseResource.link_from_parent?(@reflection)
        # The child's side needs an association named after the parent, and writes no join scope
        args[:via_relation] = @reflection.name
        args[:via_association_type] = @reflection.through_reflection? ? :has_many_through : @reflection.macro
      elsif @reflection.is_a?(ActiveRecord::Reflection::ThroughReflection)
        args[:via_relation] = child_side_relation
      else
        args[:via_relation] = @reflection.inverse_of&.name || @reflection.name
      end
    end

    helpers.new_resource_path(resource: @resource, **args)
  end

  def attach_path
    current_path = CGI.unescape(request.env["PATH_INFO"]).split("/").select(&:present?)

    Avo.root_path(
      paths: [*current_path, "new"],
      query: {
        view: @parent_resource&.view&.to_s,
        turbo_frame: params[:turbo_frame],
        for_attribute: field&.try(:for_attribute)
      }.compact
    )
  end

  # Feeds the "%{item}" interpolation in the index create/attach buttons, so it
  # returns the sentence form: a translated name stays verbatim, a generated one
  # is lowercased. The buttons upcase_first the sentence.
  def singular_resource_name
    return field.sentence_name.singularize if @parent_resource.present? && field.present?
    return reflection_resource.sentence_name if @reflection.present?

    @resource.sentence_name.presence || @resource.model_class.model_name.name.downcase
  end

  def description
    # If this is a has many association, the user can pass a description to be shown just for this association.
    return field&.description(query: @query) if @reflection.present?

    @resource.description
  end

  def show_search_input
    return false unless authorized_to_search?
    return false unless @resource.class.search_query.present?
    return false if field&.hide_search_input

    true
  end

  def authorized_to_search?
    # Hide the search if the authorization prevents it
    @resource.authorization.authorize_action("search", raise_exception: false)
  end

  def render_dynamic_filters_button
    return unless show_dynamic_filters_button?

    a_button size: :md,
      color: :primary,
      icon: "tabler/outline/filter",
      data: {
        controller: "avo-filters",
        action: "click->avo-filters#toggleFiltersArea",
        avo_filters_dynamic_filters_component_id_value: dynamic_filters_component_id
      } do
      Avo::DynamicFilters.configuration.button_label
    end
  end

  def scopes_list
    Avo::Scopes::ListComponent.new(
      scopes: @scopes,
      resource: @resource,
      turbo_frame: @turbo_frame,
      parent_record: @parent_record,
      parent_resource: @parent_resource,
      query: @query,
      loader: @resource.entity_loader(:scope)
    )
  end

  def can_render_scopes?
    Avo.plugin_manager.installed?("avo-scopes") && @scopes.present?
  end

  def back_path
    # The `return_to` param takes precedence over anything else.
    return params[:return_to] if params[:return_to].present?

    # Show Go Back link only when association page is opened
    # as a standalone page
    if @parent_resource.present? && !helpers.turbo_frame_request?
      helpers.resource_path(record: @parent_record, resource: @parent_resource)
    end
  end

  private

  def lazy_load_index_view?
    @resource.index_view_lazy_loading? && @parent_resource.blank?
  end

  def index_view_loaded?
    request.headers["Turbo-Frame"] == @resource.index_view_frame
  end

  def header_description_id
    "#{@resource.index_view_frame}_description" if lazy_load_index_view?
  end

  def index_view_frame_args
    args = {
      target: :_top,
      class: "relative flex flex-col gap-y-4",
      data: {
        controller: "resource-index",
        action: "turbo:frame-load->resource-index#loaded"
      }
    }

    unless index_view_loaded?
      args[:src] = request.fullpath
      args[:loading] = :lazy
    end

    args
  end

  # A join panel that Rails cannot add to from the parent links from the child, through the association
  # `via_relation` names. Without one that Rails can add to, Create would save a record left out of the panel.
  def create_links_the_record?
    return true unless @reflection.is_a?(ActiveRecord::Reflection::ThroughReflection)
    return true if Avo::BaseResource.link_from_parent?(@reflection)

    child_side = @reflection.klass.reflect_on_association(child_side_relation)
    child_side.present? && child_side.collection? && Avo::BaseResource.link_from_parent?(child_side)
  end

  def child_side_relation
    @reflection.inverse_of&.name || params[:resource_name]
  end

  def reflection_model_class
    @reflection.active_record.to_s
  end

  def name
    field.custom_name? ? field.name : field.plural_name
  end

  def header_visible?
    search_query_present? || filters_present? || has_many_view_types? || has_dynamic_filters? || show_search_input || can_render_scopes?
  end

  # The search box and the filter and view buttons share one row. Header content like scopes or an always-expanded
  # filter bar can show the header without any of them, and the empty row would still take the header's gap.
  def show_toolbar_row?
    show_search_input || show_dynamic_filters_button? || (filters_present? && !field&.hide_filter_button) || has_many_view_types?
  end

  def has_dynamic_filters?
    Avo.avo_dynamic_filters_installed? && @resource.has_filters?
  end

  def search_query_present?
    @resource.class.search_query.present?
  end

  def filters_present?
    @filters.present?
  end

  def has_many_view_types?
    @resource.available_view_types.count > 1
  end

  # Generate a unique component id for the current component.
  # This is used to identify the component in the DOM.
  def dynamic_filters_component_id
    @dynamic_filters_component_id ||= "dynamic_filters_component_id_#{SecureRandom.hex(3)}"
  end

  def reloadable?
    field&.reloadable?
  end

  def linkable?
    field&.linkable?
  end

  def resource_content_components_common_args
    @resource_content_components_common_args ||= {
      resources: @resources,
      resource: @resource,
      reflection: @reflection,
      parent_record: @parent_record,
      parent_resource: @parent_resource,
      pagy: @pagy,
      query: @query,
      actions: @actions,
      turbo_frame: @turbo_frame,
      index_params: @index_params
    }
  end

  def has_resources?
    @resources.present?
  end

  def show_dynamic_filters_button?
    Avo.avo_dynamic_filters_installed? &&
      @resource.has_filters? &&
      has_resources? &&
      !field&.hide_filter_button &&
      !Avo::DynamicFilters.configuration.always_expanded
  end
end
