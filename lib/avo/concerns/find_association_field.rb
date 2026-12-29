module Avo
  module Concerns
    module FindAssociationField
      # The supported association types are defined in the ASSOCIATIONS constant.
      unless defined?(ASSOCIATIONS)
        ASSOCIATIONS = ["belongs_to", "has_one", "has_many", "has_and_belongs_to_many", "array"]
      end

      # The association's type is not always known in advance, so this returns the first association field with the
      # given name
      def find_association_field(resource:, association:)
        resource.get_field_definitions.find do |field|
          (field.id == association.to_sym) && field.type.in?(ASSOCIATIONS)
        end
      end
    end
  end
end
