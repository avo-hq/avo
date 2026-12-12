# frozen_string_literal: true

class Avo::Fields::HasManyField::IndexComponent < Avo::Fields::IndexComponent
  def preview_on_index?
    return false unless @field.respond_to?(:preview_on_index?) && @field.preview_on_index?
    return false unless table_view?

    @field.preview_count.positive?
  rescue
    false
  end

  def preview_count
    @field.preview_count if @field.respond_to?(:preview_count)
  rescue
    count_from_value
  end

  def count_from_value
    value = @field.value

    value.respond_to?(:size) ? value.size : Array(value).size
  rescue
    0
  end

  private

  # The expanded row only exists in table rows for now, so other view
  # types (grid, ...) render the plain count.
  def table_view?
    @resource&.view_type&.to_sym == :table
  rescue
    false
  end
end
