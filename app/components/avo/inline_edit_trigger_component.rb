# frozen_string_literal: true

class Avo::InlineEditTriggerComponent < Avo::BaseComponent
  prop :field
  prop :path
  prop :controller, default: "inline-edit"
  prop :autofocus, default: false

  def label = t("avo.edit_item", item: @field.name).upcase_first
end
