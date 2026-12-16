module Avo
  module Resources
    module Controls
      class EditButton < BaseControl
        def initialize(**args)
          super

          @label = args[:label] || I18n.t("avo.edit").capitalize
          if args[:item].present?
            @title = I18n.t("avo.edit_item", item: args[:item]).upcase_first if title.nil?
          end
        end
      end
    end
  end
end
