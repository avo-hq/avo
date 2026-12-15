# frozen_string_literal: true

class Avo::Fields::HasOneField::ShowComponent < Avo::Fields::ShowComponent
  include Avo::ApplicationHelper
  include Avo::Fields::Concerns::FrameLoading

  def can_attach?
    policy_result = true

    if @field.present?
      reflection_resource = @field.target_resource
      if reflection_resource.present? && @resource.present?
        method_name = :"attach_#{@field.id}?"

        if @resource.authorization.has_method?(method_name, raise_exception: false)
          policy_result = @resource.authorization.authorize_action(method_name, raise_exception: false)
        end
      end
    end

    policy_result
  end

  def attach_path
    helpers.avo.send(
      :"resources_#{@resource.route_key}_associations_new_path",
      @resource.record_param,
      @field.id,
      for_attribute: @field.for_attribute
    )
  end

  def can_see_the_create_button?
    create = "create_#{@field.id}?"

    authorization_service = @resource.authorization

    # By default return true if the create method is not defined for this field
    return true unless authorization_service.has_method?(create, raise_exception: false)

    authorization_service.authorize_action(create, raise_exception: false)
  end

  def create_path
    args = {
      via_relation: via_relation,
      via_relation_class: @resource.model_class.to_s,
      via_resource_class: @resource.class,
      via_record_id: @resource.record_param,
      via_association_type: :has_one
    }

    helpers.new_resource_path(resource: @field.target_resource, **args)
  end

  private

  # Avo 2 needed no inverse, so many has_ones declared with `foreign_key:` have none. Create can link through the
  # child's belongs_to on that key instead, writing the parent's `id`, so not over a join or a custom `primary_key:`.
  def via_relation
    reflection = @field.resource.model_class.reflect_on_association(@field.association_name)
    return reflection.inverse_of.name if reflection.inverse_of.present?
    return if reflection.options[:through] || reflection.options[:primary_key]

    reflection.klass.reflect_on_all_associations(:belongs_to).find { |belongs_to|
      [belongs_to.foreign_key, (belongs_to.foreign_type if belongs_to.polymorphic?)].map(&:to_s) ==
        [reflection.foreign_key, reflection.type].map(&:to_s)
    }&.name
  end
end
