# Adds the ability to set the visibility of an item in the execution context.
module Avo
  module Fields
    module Concerns
      module Nested
        extend ActiveSupport::Concern

        attr_reader :nested

        unless defined?(NESTED_DEFAULT)
          NESTED_DEFAULT = {
            on: [:new, :edit]
          }
        end

        def initialize_nested(**args)
          if args[:nested].blank?
            @nested = {}
            return
          end

          @nested = (args[:nested] == true) ? NESTED_DEFAULT : args[:nested]

          @nested = @nested.merge(on: [:new, :edit]) if @nested[:on] == :forms
        end

        def component_for_view(view = Avo::ViewInquirer.new("index"))
          view = Avo::ViewInquirer.new(view)

          nested_on?(view) ? Avo::Fields::Common::NestedFieldComponent : super
        end

        def nested_on?(view)
          return false if view.display? || @nested[:on].nil?

          view = if view.create?
            "new"
          elsif view.update?
            "edit"
          else
            view
          end

          Array.wrap(@nested[:on]).map(&:to_s).include?(view)
        end

        def nested_resource_class(parent_model_class)
          use_resource || Avo.resource_manager.get_resource_by_model_class(parent_model_class.reflections[id.to_s].klass)
        end
      end
    end
  end
end
