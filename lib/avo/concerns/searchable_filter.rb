module Avo
  module Concerns
    # The type-to-search control of the select and multiple select filters.
    module SearchableFilter
      extend ActiveSupport::Concern

      included do
        class_attribute :searchable, default: false
      end

      # A filter that defines `search_options(query)` looks its options up as the user types, so `options` never loads.
      def server_search?
        self.class.searchable && respond_to?(:search_options)
      end

      # Flattens an `options` Hash, whose groups are nested Hashes.
      def choices(options)
        options.flat_map do |key, value|
          next {value: key.to_s, label: value.to_s} unless value.is_a?(Hash)

          choices(value).map { |choice| choice.merge(group: key.to_s) }
        end
      end

      # The applied values with their labels. A value nobody has a label for shows as it is.
      def selected_choices(applied)
        values = Array.wrap(applied).map(&:to_s).compact_blank
        return [] if values.empty?

        labels = choices(labelled_options(values)).index_by { |choice| choice[:value] }

        values.map { |value| labels[value] || {value: value, label: value} }
      end

      private

      def labelled_options(values)
        return options unless server_search?

        respond_to?(:selected_options) ? selected_options(values) : {}
      end
    end
  end
end
