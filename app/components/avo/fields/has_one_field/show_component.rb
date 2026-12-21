# frozen_string_literal: true

class Avo::Fields::HasOneField::ShowComponent < Avo::Fields::ShowComponent
  include Avo::ApplicationHelper
  include Avo::Fields::Concerns::FrameLoading

  def can_attach?
    # Attach sets the record on the parent, which Rails refuses for a through it cannot write
    return false if association_reflection.through_reflection? && !Avo::BaseResource.link_from_parent?(association_reflection)

    policy_result = true

    if @field.present? && Avo.configuration.authorization_enabled?
      reflection_resource = @field.target_resource
      if reflection_resource.present? && @resource.present?
        method_name = :"attach_#{@field.id}?"

        policy_result = if @resource.authorization.has_method?(method_name, raise_exception: false)
          @resource.authorization.authorize_action(method_name, raise_exception: false)
        else
          # Matches the attach endpoint, which refuses a missing method under explicit_authorization
          !Avo.configuration.explicit_authorization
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
    # Without a relation back to the parent, the created record would be saved unlinked
    return false if via_relation.nil?
    return true unless Avo.configuration.authorization_enabled?

    create = "create_#{@field.id}?"

    authorization_service = @resource.authorization

    # Matches the save, which refuses a missing method under explicit_authorization
    return !Avo.configuration.explicit_authorization unless authorization_service.has_method?(create, raise_exception: false)

    authorization_service.authorize_action(create, raise_exception: false)
  end

  def create_path
    args = {
      via_relation: via_relation,
      via_relation_class: @resource.model_class.to_s,
      via_resource_class: @resource.class,
      via_record_id: @resource.record_param,
      # Which side `via_relation` names, since a model that refers to itself can have the name on both
      via_association_type: association_reflection.through_reflection? ? :has_one_through : association_reflection.macro
    }

    helpers.new_resource_path(resource: @field.target_resource, **args)
  end

  private

  def association_reflection
    @association_reflection ||= @field.resource.model_class.reflect_on_association(@field.association_name)
  end

  # Create writes the parent's `id` to the child's key, which a custom `primary_key:` does not read. Avo 2 needed
  # no inverse, so without one it links through the child's belongs_to.
  def via_relation
    reflection = association_reflection
    return reflection.name if Avo::BaseResource.link_from_parent?(reflection)
    return if reflection.belongs_to? || reflection.through_reflection? || reflection.options[:primary_key]
    return reflection.inverse_of.name if reflection.inverse_of

    reflection.klass.reflect_on_all_associations(:belongs_to).find { |belongs_to|
      [belongs_to.foreign_key, (belongs_to.foreign_type if belongs_to.polymorphic?)].map(&:to_s) ==
        [reflection.foreign_key, reflection.type].map(&:to_s)
    }&.name
  end
end
