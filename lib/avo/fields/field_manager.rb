module Avo
  module Fields
    class FieldManager
      class << self
        def build
          instance = new
          instance.init_fields
          instance
        end
      end

      attr_reader :fields

      def initialize
        @fields = []
      end

      def all
        fields
          .map do |field|
            field[:name] = field[:name].to_s

            field
          end
          .uniq do |field|
            field[:name]
          end
      end

      # Loads every field class so resources can instantiate it, named by its registered field_name_attribute or else
      # by its snake_cased class name: Avo::Fields::DateTimeField -> date_time
      def init_fields
        Avo::Fields::BaseField.descendants.each do |class_name|
          next if class_name.to_s == "BaseField"

          if class_name.to_s.end_with? "Field"
            load_field class_name.get_field_name, class_name
          end
        end
      end

      def load_field(name, klass)
        return if field_exists?(name)

        fields.push(
          name: name.to_s,
          class: klass
        )
      end

      private

      def field_exists?(name)
        fields.pluck(:name).map(&:to_sym).include?(name.to_sym)
      end
    end
  end
end
