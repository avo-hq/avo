module Avo
  module Concerns
    module BorrowItemsHolder
      extend ActiveSupport::Concern

      included do
        attr_reader :items_holder
      end

      class_methods do
        def parse_block(parent:, **args, &block)
          # item = Avo::Resources::Items:: ...
          item = new(parent: parent, **args)

          # Docile runs a parent's methods (like `some_fields_method`) called in the block in the parent's context, so
          # lend the parent this item's holder until the block is parsed. https://github.com/ms-ati/docile/issues/107
          parent_item_holder = parent.items_holder
          parent.items_holder = item.items_holder

          dsl_evaluation = Docile.dsl_eval(item, &block).build

          # Restore the parent's items holder
          parent.items_holder = parent_item_holder

          dsl_evaluation
        end
      end
    end
  end
end
