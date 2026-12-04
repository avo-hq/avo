class Avo::ResourceListingComponent < Avo::BaseComponent
  include Avo::RendersViewSlots

  prop :resources
  prop :resource
  prop :reflection
  prop :parent_record
  prop :parent_resource
  prop :pagy
  prop :query
  prop :actions
  prop :turbo_frame
  prop :index_params

  def specific_view_component
    Avo.view_type_manager.component_for(@resource.view_type)
  end

  # The URL is the request that drew this list (the page, a panel's frame, the last search), so a reload keeps what
  # the user is looking at. Other view types keep state a reload would lose, like a map's zoom or a calendar's period.
  def refresh_data_attributes
    return {} unless @resource.view_type.to_s.in?(%w[table grid])

    interval = @resource.index_refresh_interval(parent_record: @parent_record, parent_resource: @parent_resource)
    return {} if interval.nil?

    {
      controller: "resource-refresh",
      resource_refresh_url_value: request.fullpath,
      resource_refresh_interval_value: interval
    }
  end

  # `try` because plugin view types are not required to inherit from BaseViewTypeComponent.
  def render_view_type?
    @resources.present? || specific_view_component.try(:renders_without_records?)
  end

  def paginator_component
    Avo::PaginatorComponent.new(
      pagy: @pagy,
      turbo_frame: @turbo_frame,
      index_params: @index_params,
      resource: @resource,
      parent_record: @parent_record,
      parent_resource: @parent_resource,
      discreet_pagination: field&.discreet_pagination,
      field_per_page: field&.per_page
    )
  end
end
