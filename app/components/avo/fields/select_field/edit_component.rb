# frozen_string_literal: true

class Avo::Fields::SelectField::EditComponent < Avo::Fields::EditComponent
  def options
    if @field.grouped_options.present?
      grouped_options_for_select(@field.grouped_options, selected: @field.value)
    else
      options_for_select(@field.options_for_select, selected: @field.value)
    end
  end

  def searchable_wrapper(&block)
    return capture(&block) unless @field.searchable

    content_tag :div, data: helpers.searchable_select_data(label: @field.name), &block
  end

  def data
    html_data = @field.get_html(:data, view: view, element: :input)
    return html_data unless @field.searchable

    {**html_data.to_h, searchable_select_target: "select"}
  end
end
