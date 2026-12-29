class Avo::ResourceComponent < Avo::BaseComponent
  include Avo::Concerns::ChecksAssocAuthorization
  include Avo::Concerns::RequestMethods
  include Avo::Concerns::HasResourceStimulusControllers
  include Avo::Concerns::RendersControls
  include Avo::RendersViewSlots

  attr_reader :fields_by_panel
  attr_reader :has_one_panels
  attr_reader :has_many_panels
  attr_reader :has_as_belongs_to_many_panels
  attr_reader :resource_tools
  attr_reader :resource
  attr_reader :view

  def can_create?
    return authorize_association_for(:create) if @reflection.present?

    @resource.authorization.authorize_action(:create, raise_exception: false)
  end

  def can_delete?
    return authorize_association_for(:destroy) if @reflection.present?

    @resource.authorization.authorize_action(:destroy, raise_exception: false)
  end

  def can_detach?
    return false if @reflection.blank? || @resource.record.blank? || !authorize_association_for(:detach)

    # If the inverse_of is a belongs_to, we need to check if it's optional in order to know if we can detach it.
    if inverse_of.is_a?(ActiveRecord::Reflection::BelongsToReflection)
      inverse_of.options[:optional]
    else
      true
    end
  end

  def detach_path
    return "/" if @reflection.blank?

    helpers.resource_detach_path(params[:resource_name], params[:id], @reflection.name.to_s, @resource.record_param)
  end

  def can_see_the_edit_button?
    return false if @resource.read_only_array?

    return authorize_association_for(:edit) if @reflection.present?

    @resource.authorization.authorize_action(:edit, raise_exception: false)
  end

  def can_see_the_destroy_button?
    return false if @resource.read_only_array?

    @resource.authorization.authorize_action(:destroy, raise_exception: false)
  end

  def can_see_the_actions_button?
    return authorize_association_for(:act_on) if @reflection.present?

    @resource.authorization.authorize_action(:act_on, raise_exception: false)
  end

  def destroy_path
    args = {record: @resource.record, resource: @resource}

    args[:referrer] = if params[:via_resource_class].present?
      back_path
    # If we're deleting a resource from a parent resource, we need to go back to the parent resource page after the deletion
    elsif @parent_resource.present?
      helpers.resource_path(record: @parent_record, resource: @parent_resource)
    end

    helpers.resource_path(**args)
  end

  def sidebars
    @sidebars ||= @item.items
      .select do |item|
        item.is_sidebar?
      end
      .map do |sidebar|
        sidebar.hydrate(view: view, resource: resource)
      end
  end

  def render_cards_component
    return unless Avo.plugin_manager.installed?("avo-dashboards")

    cards = @resource.detect_cards.visible_cards
    return if cards.empty?

    dashboard = Avo::Dashboards::BaseDashboard.new
    dashboard.grid_cols = @resource.grid_cols
    render Avo::CardsComponent.new(cards: cards, classes: "pb-4 #{dashboard.classes}")
  end

  # Callouts belong to the resource's own pages, so a panel on another record's page doesn't repeat them.
  # An array field's panel has a parent but no reflection, so the parent is what marks a panel.
  def render_callouts
    return if @parent_resource.present?

    callouts = @resource.callouts.items.map do |callout|
      render callout[:component].new(**callout.except(:component), resource: @resource)
    end.compact_blank
    return if callouts.empty?

    tag.div safe_join(callouts), class: "callouts"
  end

  private

  def via_resource?
    (params[:via_resource_class].present? || params[:via_relation_class].present?) && params[:via_record_id].present?
  end

  def keep_referrer_params
    referrer_params
  end

  def render_back_button(control)
    return if back_path.blank? || is_a_related_resource?

    via_belongs_to = params[:via_belongs_to_resource_class].present?

    tooltip = avo_tooltip_attributes(control.title)

    a_link via_belongs_to ? "javascript:void(0);" : back_path,
      style: :text,
      title: tooltip[:title],
      data: {
        hotkey: Avo::Hotkeys.key_for("navigation.go_back"),
        go_back: true,
        action: ("click->modal#close" if via_belongs_to),
        **tooltip[:data]
      }.compact,
      icon: "tabler/outline/arrow-left" do
      control.label
    end
  end

  def render_actions_list(actions_list)
    return unless can_see_the_actions_button?

    # Inside an index table row the hotkey must be managed by the index-row-navigator
    # (data-hotkey-original); page-level headers use a plain data-hotkey.
    as_index_row_control = row_controls_context?

    # `as_row_control` hydrates each action with the current record. @item is set only for the show/edit panel
    # switcher, so index rows fall back to row_controls_context? to hydrate their actions_list entries too.
    as_row_control = @item.present? || as_index_row_control

    # set_actions built @actions before any row existed and already dropped the hidden ones, so a `visible` block
    # reading the record can't tell rows apart. Rebuild the list from this row's own hydrated resource.
    actions = as_index_row_control ? row_actions : @actions

    # Actions button hotkey on index rows (ActionsComponent hands it to the index-row-navigator) and on the
    # main index, show and edit pages. The index component carries no @view, so it is detected by class.
    hotkey = Avo::Hotkeys.key_for("resource.actions") if as_index_row_control || (@parent_resource.nil? && (
      instance_of?(Avo::Views::ResourceIndexComponent) || @view&.show? || @view&.edit?
    ))

    render Avo::ActionsComponent.new(
      actions:,
      resource: @resource,
      view: @view,
      **actions_list_args(actions_list),
      as_row_control:,
      as_index_row_control:,
      hotkey: hotkey
    )
  end

  def row_actions
    @resource.get_actions
      .map { |action_bag| action_bag[:class].new(record: @resource.record, resource: @resource, view: @view, parent_record: @parent_record, parent_resource: @parent_resource, **action_bag.except(:class)) }
      .select { |action| action.is_a?(Avo::Divider) || action.visible_in_view(parent_resource: @parent_resource) }
  end

  def render_delete_button(control)
    # A related resource asks can_delete?, which runs authorize_association_for(:destroy); otherwise
    # can_see_the_destroy_button?, which checks authorize_action only.
    policy_method = is_a_related_resource? ? :can_delete? : :can_see_the_destroy_button?
    return unless send policy_method

    # Row controls use data-hotkey-original so the index-row-navigator manages it, as the edit button does;
    # otherwise @github/hotkey registers every row's button at once.
    is_row_control = row_controls_context?
    hotkey_attr = is_row_control ? :hotkey_original : :hotkey
    data_attrs = {hotkey_attr => Avo::Hotkeys.key_for("record.delete")}

    tooltip = avo_tooltip_attributes(control.title)

    a_link destroy_path,
      style: :text,
      color: :red,
      icon: "tabler/outline/trash",
      title: tooltip[:title],
      aria_label: control.title,
      data: {
        **data_attrs,
        turbo_confirm: control.confirmation_message || t("avo.are_you_sure", item: @resource.record.model_name.name.downcase),
        dependents_url: dependents_path,
        turbo_method: :delete,
        target: "control:destroy",
        control: :destroy,
        **tooltip[:data],
        "resource-id": @resource.record_param
      } do
      control.label
    end
  end

  def render_save_button(control)
    return unless can_see_the_save_button?

    tooltip = avo_tooltip_attributes(control.title)

    data_attributes = {
      hotkey: "Mod+Enter",
      turbo_confirm: @resource.confirm_on_save ? t("avo.are_you_sure") : nil,
      **tooltip[:data]
    }.compact

    add_stimulus_attributes_for(@resource, data_attributes, "saveButton")

    a_button color: :accent,
      style: :primary,
      loading: true,
      type: :submit,
      icon: "tabler/outline/device-floppy",
      title: tooltip[:title],
      aria: {label: control.title},
      data: data_attributes do
      control.label
    end
  end

  def render_edit_button(control)
    return unless can_see_the_edit_button?

    # Index row controls use data-hotkey-original, which the index-row-navigator moves to data-hotkey on the focused
    # row; registering every row's button with @github/hotkey at once makes the last one registered win.
    is_row_control = row_controls_context?
    hotkey_attr = is_row_control ? :hotkey_original : :hotkey
    data_attrs = {hotkey_attr => Avo::Hotkeys.key_for("record.edit")}

    tooltip = avo_tooltip_attributes(control.title)

    a_link edit_path,
      color: :accent,
      style: :primary,
      title: tooltip[:title],
      data: {
        **data_attrs,
        **tooltip[:data]
      }.compact,
      icon: "tabler/outline/edit" do
      control.label
    end
  end

  def render_detach_button(control)
    return unless is_a_related_resource? && can_detach?

    item = has_one_field? ? field.sentence_name : reflection_resource.sentence_name
    tooltip = avo_tooltip_attributes(control.title)

    a_link detach_path,
      icon: "tabler/outline/unlink",
      style: :text,
      title: tooltip[:title],
      aria: {label: control.title},
      data: {
        turbo_method: :delete,
        turbo_confirm: control.confirmation_message || t("avo.are_you_sure_detach_item", item: item),
        **tooltip[:data]
      } do
      control.label || t("avo.detach_item", item: item).upcase_first
    end
  end

  def render_create_button(control)
    return unless can_see_the_create_button?

    hotkey = Avo::Hotkeys.key_for("resource.new") if instance_of?(Avo::Views::ResourceIndexComponent) && @parent_resource.nil?
    tooltip = avo_tooltip_attributes(control.title)

    a_link create_path,
      color: :accent,
      style: :primary,
      icon: "tabler/outline/plus",
      title: tooltip[:title],
      aria: {label: control.title},
      data: {
        hotkey:,
        target: :create,
        **tooltip[:data]
      } do
      control.label
    end
  end

  def render_attach_button(control)
    return unless can_attach?

    tooltip = avo_tooltip_attributes(control.title)

    a_link attach_path,
      icon: "tabler/outline/link",
      style: :text,
      title: tooltip[:title],
      aria: {label: control.title},
      data: {
        turbo_frame: Avo::MODAL_FRAME_ID,
        target: :attach,
        **tooltip[:data]
      } do
      control.label
    end
  end

  def row_controls_context?
    is_a?(Avo::Index::ResourceControlsComponent)
  end

  # The confirm dialog fetches this when it opens, so rendering a list of records runs no dependents queries.
  def dependents_path
    return unless Avo::Services::DependentsService.applies_to?(@resource.record)

    helpers.avo.send :"dependents_resources_#{@resource.singular_route_key}_path", @resource.record
  end

  def is_a_related_resource?
    @reflection.present? && @resource.record.present?
  end

  def has_one_field?
    field.present? and field.instance_of? Avo::Fields::HasOneField
  end

  def inverse_of
    current_reflection = @reflection.active_record.reflect_on_all_associations.find do |reflection|
      reflection.name == @reflection.name.to_sym
    end

    inverse_of = current_reflection.inverse_of

    if inverse_of.blank? && Rails.env.development?
      puts "WARNING! Avo uses the 'inverse_of' option to determine the inverse association and figure out if the association permit or not detaching."
      # Ex: Please configure the 'inverse_of' option for the ':users' association on the 'Project' model.
      puts "Please configure the 'inverse_of' option for the '#{current_reflection.macro} :#{current_reflection.name}' association on the '#{current_reflection.active_record.name}' model."
      puts "Otherwise the detach button will be visible by default.\n\n"
    end

    inverse_of
  end
end
