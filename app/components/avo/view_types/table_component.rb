# frozen_string_literal: true

class Avo::ViewTypes::TableComponent < Avo::ViewTypes::BaseViewTypeComponent
  include Avo::ApplicationHelper

  attr_reader :pagy, :query

  def self.refreshable? = true

  # A replacement may never call its default, so its rows wait for the template. Host subclasses
  # with their own template read the ivars directly, so without a replacement they are set up front.
  def before_render
    return if @resource.index_slot_replacements.key?(:records) || @resource.index_slot_replacements.key?(:collection)

    prepare_table_rows
  end

  def prepare_table_rows
    @header_fields, @table_row_components = generate_table_row_components unless @table_row_components
  end

  # Only top-level index tables get the ARIA grid and row-navigator binding, so in a panel on a parent's show view
  # the global Shift+T / j / k shortcuts find no target.
  def table_attrs
    return {} if @parent_resource.present?

    {
      tabindex: "0",
      role: "grid",
      "aria-label": @resource.plural_name,
      data: {"index-row-navigator-target": "table", "content-focus": ""}
    }
  end

  # Not fragment-cached: a `return` in the old `cache_if` block skipped `write_fragment`, so nothing was written, and a
  # hit would hand back HTML where components are expected. Caching per row under `index_cache_key` is a follow-up.
  def generate_table_row_components
    # Initialize arrays to hold header fields and table row components
    header_fields = []
    table_row_components = []

    # Loop through each resource in @resources
    @resources.each_with_index do |resource, index|
      # Get fields for the current resource and concat them to the @header_fields
      row_fields = resource.get_fields(reflection: @reflection, only_root: true)
      header_fields.concat row_fields

      # Create a TableRowComponent instance for the resource and add it to @table_row_components
      table_row_components << resource.resolve_component(Avo::Index::TableRowComponent).new(
        resource: resource,
        fields: row_fields,
        reflection: @reflection,
        parent_record: @parent_record,
        parent_resource: @parent_resource,
        actions: @actions,
        index:
      )
    end

    # Rows can drop different fields (visible:, hide_if_blank:), so order the columns
    # as declared, not by the first row that showed each one.
    declared_labels = @resource.only_fields(only_root: true).map(&:table_header_label)
    header_fields = header_fields
      .uniq(&:table_header_label)
      .sort_by.with_index { |field, index| [declared_labels.index(field.table_header_label) || declared_labels.size, index] }

    # Every row renders its cells against the complete header, which is only
    # known once the last row's fields have been collected.
    header_fields_ids = header_fields.map(&:table_header_label)
    table_row_components.each { |table_row_component| table_row_component.header_fields = header_fields_ids }

    [header_fields, table_row_components]
  end
end
