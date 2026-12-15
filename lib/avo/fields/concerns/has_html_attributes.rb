module Avo
  module Fields
    module Concerns
      module HasHTMLAttributes
        extend ActiveSupport::Concern

        # Set by Avo or read as options by the Rails form helpers, so `attributes` can't replace them. A required
        # select with no blank option raises; Avo forms are novalidate anyway, and `aria-required` still works.
        RESERVED_HTML_ATTRIBUTES = %i[
          class style data id name value type checked multiple form required
          escape index namespace include_hidden skip_default_ids direct_upload
        ].freeze

        attr_reader :html

        # Used to get attributes for elements and views
        #
        # examples:
        # get_html :data, view: :edit, element: :input
        # get_html :classes, view: :show, element: :wrapper
        # get_html :styles, view: :index, element: :wrapper
        # get_html :attributes, view: :edit, element: :input
        def get_html(name = nil, element:, view:)
          view = view.to_sym if view.present?

          if [view, element].any?(&:nil?)
            default_attribute_value name
          end

          parsed = parse_html

          attributes = if parsed.is_a? Hash
            get_html_from_hash name, element: element, hash: parsed, view: view
          elsif parsed.is_a? Avo::HTML::Builder
            get_html_from_block name, element: element, html_builder: parsed, view: view
          elsif parsed.nil?
            # Handle empty parsed by returning an empty state
            default_attribute_value name
          end

          add_action_data_attributes(attributes, name, element)
          add_resource_data_attributes(attributes, name, element, view)

          attributes = normalize_html_attributes(attributes) if name == :attributes

          value_or_default name, attributes
        end

        private

        def value_or_default(name, attributes)
          return attributes if attributes.present?

          default_attribute_value name
        end

        # Returns Hash, HTML::Builder, or nil.
        def parse_html
          return if @html.nil?

          if @html.is_a? Hash
            @html
          elsif @html.respond_to? :call
            Avo::HTML::Builder.parse_block(record: record, resource: resource, &@html)
          end
        end

        def default_attribute_value(name)
          hash_attribute?(name) ? {} : nil
        end

        def hash_attribute?(name)
          name.in? [:data, :attributes]
        end

        # Lowercase symbol keys let an attribute the element sets itself replace these instead of rendering twice
        # (browsers keep the first copy). `aria:` is flattened because the select fields pass their own `aria:` hash.
        def normalize_html_attributes(attributes)
          return {} unless attributes.is_a?(Hash)

          attributes = attributes.to_h { |key, value| [key.to_s.downcase.to_sym, value] }
          aria = attributes.delete(:aria)
          attributes.merge!(aria.to_h { |key, value| [:"aria-#{key.to_s.dasherize.downcase}", value] }) if aria.is_a?(Hash)
          attributes.reject { |key, _| key.in?(RESERVED_HTML_ATTRIBUTES) || key.start_with?("data-") }
        end

        def add_action_data_attributes(attributes, name, element)
          return unless respond_to? :action

          if can_add_stimulus_attributes_for?(action, attributes, name, element)
            attributes.merge!(stimulus_attributes_for(action))
          end
        end

        def add_resource_data_attributes(attributes, name, element, view)
          return unless respond_to? :resource

          if can_add_stimulus_attributes_for?(resource, attributes, name, element) && view.in?([:edit, :new])
            resource_stimulus_attributes = stimulus_attributes_for(resource)

            attributes.merge!(resource_stimulus_attributes)
          end
        end

        def get_html_from_block(name = nil, element:, html_builder:, view:)
          # Least specific first, so on a merge the view's own value wins over the element's and the field-wide one.
          values = [
            html_builder.dig_stack(name),
            html_builder.dig_stack(element, name),
            html_builder.dig_stack(view, element, name)
          ]

          values_type = if hash_attribute?(name)
            :hash
          else
            :string
          end

          # A blank data hash still needs to be a Hash so the stimulus targets get merged in.
          merge_values_as(as: values_type, values: values) || default_attribute_value(name)
        end

        def get_html_from_hash(name = nil, element:, hash:, view:)
          # @todo: what if this is not a Hash but a string?
          # A copy: get_html adds this field's Stimulus targets to it, and config.field_defaults shares one hash.
          hash.dig(view, element, name)&.dup || {}
        end

        # Merge the values from all possible locations.
        # If the result is "blank", return nil so the attributes are not outputted to the DOM.
        #
        # Ex: if the style attribute is empty return `nil` instead of an empty space `" "`
        def merge_values_as(as: :array, values: [])
          result = if as == :array
            values.flatten
          elsif as == :string
            values.select do |value|
              value.is_a? String
            end.join " "
          elsif as == :hash
            values.select do |value|
              value.is_a? Hash
            end.reduce({}, :merge)
          end

          result if result.present?
        end

        def can_add_stimulus_attributes_for?(entity, attributes, name, element)
          !attributes.nil? && name == :data && element == :input && entity.present? && entity.respond_to?(:get_stimulus_controllers)
        end

        def stimulus_attributes_for(entity)
          entity.get_stimulus_controllers
            .split(" ")
            .map do |controller|
              [:"#{controller}-target", "#{id.to_s.underscore}_#{type.to_s.underscore}_input".camelize(:lower)]
            end
            .to_h
        end
      end
    end
  end
end
