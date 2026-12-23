# frozen_string_literal: true

class Avo::InlineEditTriggerComponent < Avo::BaseComponent
  include Avo::ApplicationHelper

  prop :field
  prop :path
  prop :autofocus, default: false

  def label = t("avo.edit_item", item: @field.name).upcase_first
end
