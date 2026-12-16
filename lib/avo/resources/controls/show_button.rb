module Avo
  module Resources
    module Controls
      class ShowButton < BaseControl
        def initialize(**args)
          super

          if args[:item].present?
            @title = I18n.t("avo.view_item", item: args[:item]).upcase_first if title.nil?
          end
        end
      end
    end
  end
end
