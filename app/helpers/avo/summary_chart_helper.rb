module Avo
  module SummaryChartHelper
    # The one place that says which request state travels from the index to the distribution chart, so a new filter
    # mechanism changes this helper, not the template.
    def summary_chart_params_for(field)
      # Fall back to the route's parent params: subtrees re-rendered by turbo-stream updates (e.g. X-Search-Request)
      # don't always see @parent_record, and the chart drifted to the global query_scope.
      via_record_id = @parent_record&.to_param || params[:id]
      via_resource_class = @parent_resource&.class&.to_s ||
        (params[:resource_name].present? ? Avo.resource_manager.get_resource_by_name(params[:resource_name])&.to_s : nil)

      summary_params = {
        resource_name: field.resource.route_key,
        field_id: field.id,
        via_record_id: via_record_id,
        via_resource_class: via_resource_class,
        association_name: @field&.id || params[:related_name],
        encoded_filters: @current_encoded_filters,
        scope: params[:scope],
        q: params[:q]
      }.compact

      if defined?(Avo::DynamicFilters)
        dynamic_key = Avo::DynamicFilters.configuration.param_key
        summary_params[dynamic_key] = params[dynamic_key] if params[dynamic_key].present?
      end

      summary_params
    end
  end
end
