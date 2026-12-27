# frozen_string_literal: true

class Avo::Items::SwitcherComponent < Avo::ResourceComponent
  attr_reader :resource
  attr_reader :reflection
  attr_reader :index
  attr_reader :item
  attr_reader :view

  delegate :controls,
    :title,
    :back_path,
    :edit_path,
    :can_see_the_destroy_button?,
    :can_see_the_save_button?,
    to: :@parent_component

  def initialize(
    resource: nil,
    reflection: nil,
    item: nil,
    index: nil,
    view: nil,
    form: nil,
    parent_resource: nil,
    parent_record: nil,
    parent_component: nil,
    actions: nil,
    field_component_extra_args: {}
  )
    @resource = resource
    @reflection = reflection
    @form = form
    @index = index
    @item = item
    @view = view
    @parent_resource = parent_resource
    @parent_record = parent_record
    @parent_component = parent_component
    @actions = actions
    @field_component_extra_args = field_component_extra_args
  end

  def form
    @form || nil
  end

  def render?
    # Stops rendering if the field should be hidden in reflections
    if item.is_field?
      return false if in_reflection? && item.hidden_in_reflection?(@reflection)
    end

    true
  end

  def in_reflection?
    @reflection.present?
  end

  def linkable?
    in_reflection? && has_one_field? && field.linkable?
  end

  def tab_group_component
    Avo::TabGroupComponent.new(
      resource: @resource,
      group: item.hydrate(view: view),
      index: index,
      params: params,
      form: form,
      view: view
    )
  end

  def field_component
    final_item = item.dup.hydrate(resource: @resource, record: @resource.record || item.record, user: resource.user, view: view)
    final_item.component_for_view(@view).new(field: final_item, resource: @resource, index: index, form: form, view: @view, turbo_frame_loading: :lazy, **inline_edit_args(final_item), **@field_component_extra_args)
  end

  def inline_edit_args(field)
    return {} unless field.inline_edit && resource.show_inline_edit_ids&.include?(field.id)

    # A field can be declared more than once, each time drawn its own way, so a row says which one it is
    copies = resource.only_fields.select { |declared| declared.id == field.id }
    copy = copies.index(item)
    # The form is drawn on its own, so it needs the layout this row gets from its container
    params = {inline_edit: {field: field.id, view: :show, copy:, copies: copies.size, stacked: @field_component_extra_args[:stacked]}.compact}

    {inline_edit: {
      copy:,
      path: helpers.edit_resource_path(resource: resource, record: resource.record, **params),
      # The row a save came from takes the focus back
      autofocus: request.query_parameters.slice(:inline_edit).to_query == params.to_query
    }}
  end

  def panel_component
    Avo::Items::PanelComponent.new(
      actions: @actions,
      form: form,
      index: index,
      item: item.hydrate(view: view),
      parent_component: @parent_component,
      parent_record: @parent_record,
      parent_resource: @parent_resource,
      reflection: @reflection,
      resource: @resource,
      view: view
    )
  end
end
