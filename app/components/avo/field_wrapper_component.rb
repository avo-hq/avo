# frozen_string_literal: true

class Avo::FieldWrapperComponent < Avo::BaseComponent
  include Avo::Concerns::HasResourceStimulusControllers
  include Avo::Concerns::HasFieldTooltips

  prop :collapsable, default: false
  prop :dash_if_blank, default: true
  prop :data, default: {}.freeze
  prop :density, default: :default
  prop :help
  prop :label_help
  prop :field
  prop :form
  prop :full_width, default: false
  prop :label
  prop :resource
  prop :stacked
  prop :style, default: ""
  prop :view, default: Avo::ViewInquirer.new(:show).freeze
  prop :label_for do |value|
    value&.to_sym
  end
  prop :inline_edit
  prop :args, kind: :**, default: {}.freeze

  def after_initialize
    @action = @field.action
    @classes = @args.dig(:class) || ""
  end

  def classes(extra_classes = "")
    class_names("field-wrapper",
      @classes,
      extra_classes,
      @field.width_class,
      @field.get_html(:classes, view: @view, element: :wrapper),
      {
        "field-wrapper--stacked": stacked?,
        "field-wrapper--full-width": full_width?,
        "inline-edit-row inline-edit-cell": @inline_edit,
        "field-wrapper--density-#{@density}": @density && @density != :default,
      })
  end

  def style
    "#{@style} #{@field.get_html(:style, view: @view, element: :wrapper)}"
  end

  def wrapper_attributes
    @field.get_html(:attributes, view: @view, element: :wrapper)
  end

  def label_classes
    class_names("field-wrapper__label", @field.get_html(:classes, view: @view, element: :label))
  end

  # Returned as-is so a blank value stays `nil` and `content_tag` omits the
  # attribute instead of rendering an empty `style` on every field wrapper.
  def label_style
    @field.get_html(:style, view: @view, element: :label)
  end

  # The slot goes first so field-declared data merges on top of it rather than
  # replacing it — `[data-slot="label"]` is a selector the app relies on.
  def label_data
    {slot: "label"}.merge(@field.get_html(:data, view: @view, element: :label))
  end

  def label_attributes
    @field.get_html(:attributes, view: @view, element: :label)
  end

  def content_classes
    class_names("field-wrapper__content", @field.get_html(:classes, view: @view, element: :content))
  end

  def content_style
    @field.get_html(:style, view: @view, element: :content)
  end

  def content_data
    {slot: "value"}.merge(@field.get_html(:data, view: @view, element: :content))
  end

  def content_attributes
    @field.get_html(:attributes, view: @view, element: :content)
  end

  def label
    @label || @field.name
  end

  def label_for
    @label_for || @field.form_field_label
  end

  delegate :show?, :edit?, to: :@view, prefix: :on

  def help
    Avo::ExecutionContext.new(target: @help || @field.help, record: record, resource: @resource, view: @view).handle
  end

  def label_help
    Avo::ExecutionContext.new(target: @label_help || @field.label_help, record: record, resource: @resource, view: @view).handle
  end

  def label_text_classes
    class_names("self-center", "label-tooltip": label_tooltip.present?)
  end

  # Collapsable content fills the row like a block-shaped field does, so its
  # anchor keeps that width too.
  def block_tooltip_anchor?
    collapsable? || @field.tooltip_anchor == :block
  end

  def record
    @resource.present? ? @resource.record : nil
  end

  def data
    attributes = {
      field_id: @field.id,
      field_type: @field.type,
      **@data
    }

    # Fetch the data attributes off the html option
    wrapper_data_attributes = @field.get_html :data, view: @view, element: :wrapper
    if wrapper_data_attributes.present?
      attributes.merge! wrapper_data_attributes
    end

    # Add the built-in stimulus integration data tags.
    if @resource.present?
      add_stimulus_attributes_for(@resource, attributes)
    end

    if @action.present?
      add_stimulus_attributes_for(@action, attributes)
    end

    if @inline_edit
      add_controller(attributes, "inline-edit-row")
      attributes[:inline_edit_copy] = @inline_edit[:copy]
    end
    add_resizable_editor_attributes(attributes) if @view.form? && @field.resizable_editor?

    attributes[:action_target] = "requiredField" if required_on_action_form?

    attributes
  end

  def required?
    return @required if defined?(@required)

    @required = on_edit? && @field.is_required?
  end

  # An action runs straight from its modal, with no record validations to stop it, so the form holds back the submit.
  # Only an explicit `required` counts: an inferred one guards saving the record, which an action never does.
  def required_on_action_form?
    return false if @action.nil? || @field.required.nil?

    required? && !@field.is_readonly? && !@field.is_disabled?
  end

  def blank_error_message
    I18n.t("avo.item_cant_be_blank", item: label)
  end

  def stacked?
    # The field declaration is the user's explicit intent, so it wins over the
    # layout default a parent component passes in (sidebars, preview, etc.).
    return @field.stacked unless @field.stacked.nil?

    # Fallback to what the rendering component asked for
    return @stacked unless @stacked.nil?

    # Fallback to defaults
    Avo.configuration.field_wrapper_layout == :stacked
  end

  def full_width?
    @full_width
  end

  def render_dash?
    @field.value.blank? && @dash_if_blank
  end

  def collapsable?
    @collapsable
  end

  private

  def add_controller(attributes, name)
    controllers = [
      attributes.delete(:controller),
      attributes.delete("controller"),
      name
    ].compact_blank.flat_map { |value| value.to_s.split }.uniq

    attributes[:controller] = controllers.join(" ")
  end

  def add_resizable_editor_attributes(attributes)
    add_controller(attributes, "resizable-editor")
    attributes[:resizable_editor_target_selector_value] = @field.resizable_editor_target_selector
    attributes[:resizable_editor_storage_key_value] = resizable_editor_storage_key
  end

  def resizable_editor_storage_key
    scope = if @action.present?
      ["actions", @action.to_param, @resource&.route_key]
    else
      ["resources", @resource&.route_key || @field.type]
    end

    [*scope, "fields", @field.id, "height"].compact.join(".")
  end
end
