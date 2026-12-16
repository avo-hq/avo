# This concern helps us figure out what kind of items (field, tool, tab_group, or panel) have been passed to the resource or action.
module Avo
  module Concerns
    module HasItemType
      def is_field?
        is_a?(Avo::Fields::BaseField)
      end

      def is_heading?
        is_a?(Avo::Fields::HeadingField)
      end

      def is_panel?
        is_a?(Avo::Resources::Items::Panel)
      end

      def is_card?
        is_a?(Avo::Resources::Items::Card)
      end

      def is_header?
        is_a?(Avo::Resources::Items::Header)
      end

      def is_tool?
        is_a?(Avo::BaseResourceTool)
      end

      def is_tab?
        is_a?(Avo::Resources::Items::Tab)
      end

      def is_tab_group?
        is_a?(Avo::Resources::Items::TabGroup)
      end

      def is_sidebar?
        is_a?(Avo::Resources::Items::Sidebar)
      end

      def is_collaboration?
        is_a?(Avo::Resources::Items::Collaboration)
      end
    end
  end
end
