# frozen_string_literal: true

class Avo::ClipboardComponent < Avo::BaseComponent
  prop :value

  def before_render
    @duration_value = 2500
  end

  def render?
    @value.present?
  end
end
