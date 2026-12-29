# frozen_string_literal: true

class Avo::Fields::BelongsToField::IndexComponent < Avo::Fields::IndexComponent
  def resource_view_path
    options = {return_to: helpers.return_to_current_page}
    if @field.link_to_record && @parent_record.present?
      options[:via_resource_class] = @parent_resource.class
      options[:via_record_id] = @parent_record.to_param
    end

    helpers.resource_view_path(record: @field.index_link_to_record, resource: @field.index_link_to_resource, **options)
  end
end
