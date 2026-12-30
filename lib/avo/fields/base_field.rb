module Avo
  module Fields
    class BaseField
      extend ActiveSupport::DescendantsTracker

      prepend Avo::Concerns::HasItemType
      prepend Avo::Concerns::IsResourceItem
      include Avo::Concerns::IsVisible
      include Avo::Concerns::VisibleInDifferentViews
      include Avo::Concerns::HasHelpers
      include Avo::Fields::Concerns::HasFieldName
      include Avo::Fields::Concerns::HasDefault
      include Avo::Fields::Concerns::HasHTMLAttributes
      include Avo::Fields::Concerns::HasResizableEditor
      include Avo::Fields::Concerns::HandlesFieldArgs
      include Avo::Fields::Concerns::IsReadonly
      include Avo::Fields::Concerns::IsDisabled
      include Avo::Fields::Concerns::IsRequired
      include Avo::Fields::Concerns::UseViewComponents
      include Avo::Fields::Concerns::DomId

      include ActionView::Helpers::UrlHelper
      # Rails 8.2 extracted link_to, button_to and current_page? into NavigationHelper
      # (rails/rails#58735). Without it, link_to on a resource is a NoMethodError there.
      include ActionView::Helpers::NavigationHelper if defined?(ActionView::Helpers::NavigationHelper)

      delegate :app, to: ::Avo::Current
      delegate :view_context, to: :app
      delegate :context, to: :app
      delegate :simple_format, :content_tag, to: :view_context
      delegate :main_app, to: :view_context
      delegate :avo, to: :view_context
      delegate :t, to: ::I18n

      attr_reader :id
      attr_reader :block
      attr_reader :required
      attr_reader :readonly
      attr_reader :sortable
      attr_reader :summarizable
      attr_reader :nullable
      attr_reader :null_values
      attr_reader :format_using
      attr_reader :format_display_using
      attr_reader :format_index_using
      attr_reader :format_show_using
      attr_reader :format_edit_using
      attr_reader :format_new_using
      attr_reader :format_form_using
      attr_reader :autocomplete
      attr_reader :label_help
      attr_reader :default
      attr_reader :stacked
      attr_reader :size
      attr_reader :for_presentation_only
      attr_reader :for_attribute

      # Private options
      attr_reader :computable # if allowed to be computable
      attr_reader :computed # if block is present
      attr_reader :computed_value # the value after computation
      attr_reader :copyable # if allowed to be copyable
      attr_reader :inline_edit # false keeps it out of inline editing

      # Hydrated payload
      attr_accessor :record
      attr_accessor :action
      attr_accessor :user
      attr_accessor :panel_name
      attr_accessor :width

      class_attribute :field_name_attribute

      # What the stored value is written in ("HTML", "Markdown"), for a writer that never sees the form's editor.
      class_attribute :value_format, instance_accessor: false

      # Set later, by hydrate or a memo. Declared in initialize, in one order, so a field class keeps one instance
      # variable layout: past 8 layouts Ruby warns ("reached 8 shape variations") and reads them slower.
      LATER_INSTANCE_VARIABLES = %i[
        @width_option @user @type @attribute_id @parent @table_header_label @table_header_class
      ].freeze

      def initialize(id, **args, &block)
        @id = id
        @name = args[:name]
        @translation_key = args[:translation_key]
        @block = block
        @required = args.dig(:required) # Value if :required present on args, nil otherwise
        @readonly = args[:readonly] || false
        @disabled = args[:disabled] || false
        @sortable = args[:sortable] || false
        @summarizable = args[:summarizable] || false
        @nullable = args[:nullable] || false
        @null_values = args[:null_values] || [nil, ""]
        @format_using = args[:format_using]
        @format_display_using = args[:format_display_using]

        @format_index_using = args[:format_index_using]
        @format_show_using = args[:format_show_using]
        @format_edit_using = args[:format_edit_using]
        @format_new_using = args[:format_new_using]
        @format_form_using = args[:format_form_using]
        @update_using = args[:update_using]
        @placeholder = args[:placeholder]
        @autocomplete = args[:autocomplete]
        @autofocus = args[:autofocus]
        @help = args[:help]
        @label_help = args[:label_help]
        @tooltip = args[:tooltip]
        @label_tooltip = args[:label_tooltip]
        @value_format = args[:value_format]
        @default = args[:default]
        @visible = args[:visible]
        @hide_if_blank = args[:hide_if_blank]
        @html = args[:html]
        @view = Avo::ViewInquirer.new(args[:view])
        @value = args[:value]
        @stacked = args[:stacked]
        @size = args[:size] || :md
        @for_presentation_only = args[:for_presentation_only] || false
        @resource = args[:resource]
        @action = args[:action]
        @components = args[:components] || {}
        @for_attribute = args[:for_attribute]
        @meta = args[:meta]
        @copyable = args[:copyable] || false
        @inline_edit = args.fetch(:inline_edit, true)
        @react_on = Array.wrap(args[:react_on]).map(&:to_s)
        @record = args[:record]

        @args = args

        @computable = true
        @computed = block.present?
        @computed_value = nil
        @resource_scoped_translation_key_for = nil
        @resource_scoped_translation_key = nil

        @width = args[:width] || 100
        LATER_INSTANCE_VARIABLES.each { |name| instance_variable_set(name, nil) }

        if @stacked.nil? && width_option.present? && width_option != 100
          @stacked = true
        end

        post_initialize if respond_to?(:post_initialize)
      end

      def width_option
        @width_option ||= execute_context(@width)
      end

      def value_format
        (@value_format || self.class.value_format).presence&.to_s
      end

      def translation_key
        @translation_key || resource_scoped_translation_key || shared_translation_key
      end

      def shared_translation_key
        "avo.field_translations.#{@id}"
      end

      # Looked up dozens of times per field (name, help, placeholder), and the resource's key rebuilds an inflection.
      def resource_scoped_translation_key
        return if @resource.blank?
        return @resource_scoped_translation_key if @resource_scoped_translation_key_for.equal?(@resource)

        @resource_scoped_translation_key_for = @resource
        @resource_scoped_translation_key = "#{@resource.translation_key}.fields.#{@id}"
      end

      def translated_name(default:)
        translate_field_name(count: 1, default: default)
      end

      def translated_plural_name(default:)
        translate_field_name(count: 2, default: default)
      end

      def width_class
        case width_option
        when 25
          "w-1/4"
        when 33
          "w-1/3"
        when 50
          "w-1/2"
        when 66
          "w-2/3"
        when 75
          "w-3/4"
        when 100
          "w-full"
        else
          "w-full"
        end
      end

      # Getting the name of the resource (user/users, post/posts)
      # We'll first check to see if the user passed a name
      # Secondly we'll try to find a translation key
      # We'll fallback to humanizing the id
      def name
        if custom_name?
          Avo::ExecutionContext.new(target: @name).handle
        elsif name_override.present?
          name_override
        elsif name_from_translation?
          translated_name default: default_name
        else
          default_name
        end
      end

      def name_override = nil

      # The name as it should read inside a sentence, e.g. "Attach payment method".
      # A resolved translation is used verbatim; only the generated fallback is lowercased.
      def sentence_name
        return name.humanize(capitalize: false) unless name_from_translation?

        translated_name(default: default_name.humanize(capitalize: false))
      end

      def plural_name
        default = name.pluralize

        if translation_key
          translated_plural_name default: default
        else
          default
        end
      end

      def table_header_label
        @table_header_label ||= name
      end

      def table_header_class
        @table_header_class ||= ""
      end

      def custom_name?
        !@name.nil?
      end

      def default_name
        @id.to_s.humanize(keep_id_suffix: true)
      end

      def help
        return @help unless @help.nil?

        translated_option(:help)
      end

      # Hover text for the value: anchored to the value itself on Index and
      # Show, to the input on forms. Resolved here rather than in the wrapper
      # because the Index header renders the label outside any wrapper.
      def tooltip
        execute_context(@tooltip.nil? ? translated_option(:tooltip) : @tooltip)
      end

      # Hover text for the label, on every view and on the Index header.
      def label_tooltip
        execute_context(@label_tooltip.nil? ? translated_option(:label_tooltip) : @label_tooltip)
      end

      # How the value tooltip anchors to the rendered value. `:inline` hugs the
      # value so the bubble sits over a badge or a date rather than mid-row;
      # fields whose value fills the row (editors, maps, progress bars) answer
      # `:block` so the anchor keeps their width instead of collapsing it.
      def tooltip_anchor
        :inline
      end

      def placeholder
        target = if !@placeholder.nil?
          @placeholder
        else
          translated_option(:placeholder).presence || default_placeholder
        end

        Avo::ExecutionContext.new(target: target, record: record, resource: @resource, view: @view).handle
      end

      def autofocus?
        execute_context(@autofocus)
      end

      def default_placeholder
        name
      end

      def attribute_id = (@attribute_id ||= @for_attribute || @id)

      def value(property = nil)
        return @value if @value.present?

        property ||= attribute_id

        # Get record value
        final_value = @record.send(property) if is_model?(@record) && @record.respond_to?(property)

        # On new views and actions modals we need to prefill the fields with the default value if value is nil
        if final_value.nil? && should_fill_with_default_value? && @default.present?
          final_value = computed_default_value
        end

        # Run computable callback block if present
        if computable && @block.present?
          final_value = execute_context(@block)
        end

        # Format value based on available formatter
        format_value(final_value)
      end

      def execute_context(target, **extra_args)
        Avo::ExecutionContext.new(
          target:,
          record: @record,
          resource: @resource,
          view: @view,
          field: self,
          include: self.class.included_modules,
          **extra_args
        ).handle
      end

      # Fills the record with the received value on create and update actions.
      def fill_field(record, key, value, params)
        key = @for_attribute.to_s if @for_attribute.present?
        return record unless has_attribute?(record, key)

        record.public_send(:"#{key}=", apply_update_using(record, key, value, resource))

        record
      end

      def apply_update_using(record, key, value, resource)
        return value if @update_using.nil?

        Avo::ExecutionContext.new(
          target: @update_using,
          record:,
          key:,
          value:,
          resource:,
          field: self,
          include: self.class.included_modules
        ).handle
      end

      # The class answers without building the record's full method list; `methods` still decides singleton and
      # delegated methods. Not `respond_to?`: it leaves out protected methods and the columns a `select` skipped.
      def has_attribute?(record, attribute)
        record.class.method_defined?(attribute) || record.methods.include?(attribute.to_sym)
      end

      # Try to see if the field has a different database ID than it's name
      def database_id
        foreign_key
      rescue
        id
      end

      def has_own_panel?
        false
      end

      def resolve_attribute(value)
        value
      end

      def to_permitted_param
        id.to_sym
      end

      def record_errors
        record.present? ? record.errors : {}
      end

      def type
        @type ||= self.class.name.demodulize.to_s.underscore.gsub("_field", "")
      end

      def custom?
        !method(:initialize).source_location.first.include?("lib/avo/field")
      rescue
        true
      end

      def visible_in_reflection?(reflection = nil)
        true
      end

      def hidden_in_reflection?(reflection = nil)
        !visible_in_reflection?(reflection)
      end

      def options_for_filter
        options
      end

      def updatable
        !is_disabled? && visible?
      end

      def visible?
        return false if hidden_because_blank?

        super
      end

      def hidden_because_blank?
        return false if @hide_if_blank.nil?

        views = normalize_views(Array.wrap(@hide_if_blank))
        return false unless views.include?(:all) || views.include?(view&.to_sym)

        # Containers hydrate their items with the view and resource only.
        hydrate(record: resource.record) if record.nil? && resource.present?

        field_value = value

        # Ask a relation with EXISTS instead of loading every row.
        field_value.is_a?(ActiveRecord::Relation) ? field_value.none? : field_value.blank?
      end

      # Used by Avo to fill the record with the default value on :new and :edit views
      def assign_value(record:, value:)
        id = (type == "belongs_to") ? foreign_key : database_id

        if record.send(id).nil?
          record.send(:"#{id}=", value)
        end
      end

      def form_field_label
        id
      end

      def meta
        Avo::ExecutionContext.new(target: @meta, record: record, resource: @resource, view: @view).handle
      end

      def parent
        @parent ||= fetch_parent
      end

      private

      # Resolve a field-adjacent string (help, placeholder, include_blank) from
      # the same translation_key siblings the field name uses: resource-scoped
      # first, then the shared field_translations key.
      def translated_option(option)
        translation_lookup_keys.each do |key|
          translation = I18n.t("#{key}.#{option}", default: nil)
          return translation if translation.present?
        end

        nil
      end

      # Whether #name resolves through a translation key rather than a supplied name.
      # Field discovery assigns a name to every association field, so a custom name
      # is not necessarily developer-authored -- only a translation is trusted verbatim.
      def name_from_translation?
        !custom_name? && name_override.blank? && !translation_key.nil?
      end

      def translate_field_name(count:, default:)
        translation_lookup_keys.each do |key|
          translation = t(key, count: count, default: nil)
          return translation if translation.present?
        rescue I18n::InvalidPluralizationData
          next
        end

        model_attribute_translation(count:) || default
      end

      # The blank default stops human_attribute_name from falling back to the humanized
      # attribute, so only a real activerecord.attributes or attributes translation returns.
      # It also keeps a miss from raising under config.i18n.raise_on_missing_translations = :strict.
      def model_attribute_translation(count:)
        return if @translation_key.present? || !Avo.configuration.model_attribute_translations

        model_class = @resource.try(:model_class)
        return unless model_class.respond_to?(:human_attribute_name)

        model_class.human_attribute_name(@id, count: count, default: "").presence
      rescue I18n::InvalidPluralizationData
        # A Hash under attributes.<id> (Rails' nested-attribute labels) is not this field's label.
        nil
      end

      def translation_lookup_keys
        return [translation_key] if @translation_key.present?

        keys = []
        keys << resource_scoped_translation_key if resource_scoped_translation_key.present?
        keys << shared_translation_key
        keys
      end

      def fetch_parent
        params = Avo::Current.params
        return nil if params.blank?

        via_record_id = params[:via_record_id]
        via_relation_class = params[:via_relation_class]

        return nil if via_record_id.blank? || via_relation_class.blank?
        resource = get_resource_by_model_class(via_relation_class)
        resource.find_record(via_record_id, params: params)
      end

      def model_or_class(model)
        model.instance_of?(String) ? "class" : "model"
      end

      def is_model?(model)
        model_or_class(model) == "model"
      end

      def should_fill_with_default_value?
        on_create? || in_action?
      end

      def on_create?
        @view.in?(%w[new create])
      end

      def in_action?
        @action.present?
      end

      def get_resource_by_model_class(model_class)
        resource = Avo.resource_manager.get_resource_by_model_class(model_class)

        resource || (raise Avo::MissingResourceError.new(model_class, self))
      end

      def format_value(value)
        final_value = value

        formatters_by_view = {
          index: [:format_index_using, :format_display_using, :format_using],
          show: [:format_show_using, :format_display_using, :format_using],
          edit: [:format_edit_using, :format_form_using, :format_using],
          new: [:format_new_using, :format_form_using, :format_using]
        }

        current_view = @view.to_sym
        applicable_formatters = formatters_by_view[current_view]

        applicable_formatters&.each do |formatter|
          formatter_value = instance_variable_get(:"@#{formatter}")
          if formatter_value.present?
            return execute_context(formatter_value, value: final_value)
          end
        end

        default_format_value(final_value)
      end

      def default_format_value(value)
        value
      end
    end
  end
end
