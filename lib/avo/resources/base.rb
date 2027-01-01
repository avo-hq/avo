module Avo
  module Resources
    class Base
      extend ActiveSupport::DescendantsTracker

      include ActionView::Helpers::UrlHelper
      # Rails 8.2 extracted link_to, button_to and current_page? into NavigationHelper
      # (rails/rails#58735). Without it, link_to on a resource is a NoMethodError there.
      include ActionView::Helpers::NavigationHelper if defined?(ActionView::Helpers::NavigationHelper)
      include Avo::Concerns::HasFieldDiscovery
      include Avo::Concerns::HasItems
      include Avo::Concerns::CanReplaceItems
      include Avo::Concerns::HasControls
      include Avo::Concerns::HasViewSlots
      include Avo::Concerns::HasResourceStimulusControllers
      include Avo::Concerns::ModelClassConstantized
      include Avo::Concerns::HasDescription
      include Avo::Concerns::HasCover
      include Avo::Concerns::HasAvatar
      include Avo::Concerns::HasHelpers
      include Avo::Concerns::Hydration
      include Avo::Concerns::Pagination
      include Avo::Concerns::HasDiscreetInformation
      include Avo::Concerns::HasCallouts
      include Avo::Concerns::RowControlsConfiguration
      include Avo::Concerns::SafeCall
      include Avo::Concerns::AbstractResource

      abstract_resource!

      # Avo::Current methods
      delegate :context, to: Avo::Current
      def current_user
        Avo::Current.user
      end
      delegate :params, to: Avo::Current
      delegate :request, to: Avo::Current
      delegate :view_context, to: Avo::Current

      # view_context methods
      delegate :simple_format, :content_tag, to: :view_context
      delegate :main_app, to: :view_context
      delegate :avo, to: :view_context
      delegate :resource_path, to: :view_context
      delegate :resources_path, to: :view_context

      # I18n methods
      delegate :t, to: ::I18n

      # class methods
      delegate :class_name, to: :class
      delegate :sentence_name, to: :class
      delegate :route_key, to: :class
      delegate :singular_route_key, to: :class

      attr_accessor :view
      attr_accessor :reflection
      attr_accessor :user
      attr_accessor :record
      attr_accessor :show_inline_edit_ids

      class_attribute :id, default: :id
      class_attribute :title # TODO: extract this to HasTitle concern
      class_attribute :icon
      class_attribute :search, default: {}
      class_attribute :includes, default: []
      class_attribute :attachments, default: []
      class_attribute :single_includes, default: []
      class_attribute :single_attachments, default: []
      class_attribute :authorization_policy
      class_attribute :custom_translation_key
      # No default here so an unset resource falls through to
      # Avo.configuration.default_view_type in #view_type.
      class_attribute :default_view_type
      class_attribute :index_view_loading, default: :eager
      class_attribute :index_refresh_every
      class_attribute :devise_password_optional, default: false
      class_attribute :scopes_loader
      class_attribute :filters_loader
      class_attribute :view_types
      class_attribute :grid_view
      class_attribute :table_view
      class_attribute :grid_cols, default: 3
      class_attribute :confirm_on_save, default: false
      class_attribute :inline_edit
      class_attribute :visible_on_sidebar, default: true
      class_attribute :hotkey, default: nil
      class_attribute :color, default: nil
      class_attribute :index_query, default: -> {
        query
      }
      class_attribute :find_record_method, default: -> {
        # Check if the model uses FriendlyId and handle accordingly
        # If scope is configured, use the default find behavior
        if model_class.respond_to?(:friendly_id_config) && !model_class.friendly_id_config.respond_to?(:scope)
          if id.is_a?(Array)
            # For arrays, use the slug column
            query.where(model_class.friendly_id_config.slug_column => id)
          else
            # For single values, use find_by_slug method
            query.friendly.find(id)
          end
        else
          # Standard Rails find behavior for non-FriendlyId models
          query.find id
        end
      }
      class_attribute :after_create_path, default: :show
      class_attribute :after_update_path, default: :show
      class_attribute :record_selector, default: true
      class_attribute :keep_filters_panel_open, default: false
      class_attribute :extra_params
      class_attribute :link_to_child_resource, default: false
      class_attribute :map_view
      class_attribute :components, default: {}
      class_attribute :default_sort_column, default: :created_at
      class_attribute :default_sort_direction, default: :desc
      class_attribute :external_link, default: nil

      class_attribute :abstract, default: false

      # EXTRACT:
      class_attribute :ordering

      class << self
        delegate :t, to: ::I18n
        delegate :context, to: ::Avo::Current

        # This resolves the scope when doing "where" queries (not find queries)
        #
        # It's used to apply the authorization feature.
        def query_scope(**)
          authorization.apply_policy Avo::ExecutionContext.new(
            target: index_query,
            query: model_class
          ).handle
        end

        # This resolves the scope when finding records (not "where" queries)
        #
        # It's used to apply the authorization feature.
        def find_scope
          authorization.apply_policy model_class
        end

        def authorization
          Avo::Services::AuthorizationService.new Avo::Current.user, model_class, policy_class: authorization_policy
        end

        # Whether a record created from this association's panel is linked by setting it on the parent. Rails writes a
        # join record only for an association that is not nested and whose source holds the key.
        def link_from_parent?(reflection)
          return !reflection.polymorphic? if reflection.belongs_to?
          return true if reflection.is_a?(ActiveRecord::Reflection::HasAndBelongsToManyReflection)

          reflection.through_reflection? && !reflection.nested? && reflection.source_reflection.belongs_to?
        end

        def valid_association_name(record, association_name)
          # The model's own name, not the request's, so `send` never sees user input.
          record.class.reflect_on_association(association_name)&.name&.to_s
        end

        def valid_attachment_name(record, association_name)
          # The model's own name, not the request's, so `send` never sees user input.
          record.class.reflect_on_attachment(association_name)&.name&.to_s
        end

        def get_available_models
          ApplicationRecord.descendants
        end

        def get_model_by_name(model_name)
          get_available_models.find do |m|
            m.to_s == model_name.to_s
          end
        end

        # Returns the model class being used for this resource.
        #
        # The Resource instance has a model_class method too so it can support the STI use cases
        # where we figure out the model class from the record
        def model_class(record_class: nil)
          # get the model class off of the static property
          return constantized_model_class if @model_class.present?

          # get the model class off of the record for STI models
          return record_class if record_class.present?

          # generate a model class
          class_name.safe_constantize
        end

        # This is used as the model class ID
        # We use this instead of the route_key to maintain compatibility with uncountable models
        # With uncountable models route key appends an _index suffix (Fish->fish_index)
        # Example: User->users, MediaItem->media_items, Fish->fish
        def model_key
          @model_key ||= model_class.model_name.plural
        end

        def class_name
          @class_name ||= to_s.delete_prefix("Avo::Resources::")
        end

        # MD5 of the resource file, its policy file and the installed Avo and
        # plugin versions (`Avo.cache_version`), so editing either file or
        # upgrading any gem busts every cached row of the resource. A packed
        # app's files don't change while it runs, so the digest is computed once
        # per class there; in development they do, so it is computed on every
        # call.
        def file_hash
          return compute_file_hash unless Avo::PACKED

          @file_hash ||= compute_file_hash
        end

        def compute_file_hash
          content_to_be_hashed = ""

          file_base = class_name.underscore
          resource_path = Rails.root.join("app", "avo", "resources", "#{file_base}.rb").to_s
          if File.file? resource_path
            content_to_be_hashed += File.read(resource_path)
          end

          # policy file hash
          policy_path = Rails.root.join("app", "policies", "#{file_base.gsub("_resource", "")}_policy.rb").to_s
          if File.file? policy_path
            content_to_be_hashed += File.read(policy_path)
          end

          # The code that renders the row lives in gems too: a new Avo or plugin
          # version changes the markup without touching either file above.
          content_to_be_hashed += Avo.cache_version

          Digest::MD5.hexdigest(content_to_be_hashed)
        end

        # Last segment only — used for display, translation keys, and initials
        def demodulized_class_name
          class_name.demodulize
        end

        # Slash-separated URL slug: "accounts/invoices", "users"
        def route_path
          parts = class_name.split("::")
          parts.map!(&:underscore)
          parts[-1] = parts[-1].pluralize
          parts.join("/")
        end

        # Underscore-joined Rails resource identifier: "accounts_invoices", "users"
        def route_key
          route_path.tr("/", "_")
        end

        def singular_route_key
          route_key.singularize
        end

        # Same as route_path — resolves to the correct namespaced controller inside isolate_namespace
        def controller_path
          route_path
        end

        def translation_key
          custom_translation_key || "avo.resource_translations.#{class_name.underscore}"
        end
        alias_method :translation_key=, :custom_translation_key=

        def name
          name_from_translation_key(count: 1, default: demodulized_class_name.underscore.humanize)
        end
        alias_method :singular_name, :name

        def initials
          name.to_s.split(" ").map(&:first).join("").first(2).upcase
        end

        def plural_name
          name_from_translation_key(count: 2, default: name.pluralize)
        end

        # Get the name from the translation_key and fallback to default
        # It can raise I18n::InvalidPluralizationData when using only resource_translation without pluralization keys like: one, two or other key
        # Example:
        # ---
        # en:
        #   avo:
        #     resource_translations:
        #       product:
        #         save: "Save product"
        def name_from_translation_key(count:, default:)
          t(translation_key, count:, default:)
        rescue I18n::InvalidPluralizationData
          default
        end

        # The name as it should read inside a sentence, e.g. "Create new payment method".
        # A resolved translation is used verbatim; only the generated fallback is lowercased.
        def sentence_name
          name_from_translation_key(
            count: 1,
            default: demodulized_class_name.underscore.humanize(capitalize: false)
          )
        end

        def underscore_name
          name.demodulize.underscore
        end

        def navigation_label
          plural_name
        end

        def find_record(id, query: nil, params: nil)
          query ||= find_scope # If no record is given we'll use the default

          if single_includes.present?
            query = query.includes(*single_includes)
          end

          if single_attachments.present?
            single_attachments.each do |attachment|
              query = query.send(:"with_attached_#{attachment}")
            end
          end

          Avo::ExecutionContext.new(
            target: find_record_method,
            query: query,
            id: id,
            params: params,
            model_class:
          ).handle
        end

        def custom_find_record_method? = !find_record_method.equal?(Avo::Resources::Base.find_record_method)

        # The records `ids` name, each the way `find_record` finds one: by its `to_param`, through
        # `find_record_method`. One entry per id, in order, nil where an id names no record in `query`.
        #
        # The finder is asked for the whole set first, then once per id it did not name: a finder
        # that takes one id at a time, or a missing record.
        def find_records(ids, query: nil, params: nil)
          query ||= find_scope
          ids = ids.map(&:to_s)

          found = begin
            ids.many? ? Array.wrap(find_record(ids.uniq, query:, params:)).index_by { |record| record.to_param.to_s } : {}
          rescue
            {}
          end

          (ids - found.keys).each do |id|
            found[id] = find_record(id, query:, params:)
          rescue ActiveRecord::ActiveRecordError, RangeError, ArgumentError, TypeError
            nil
          end

          # Avo's own finder reads through `query`. A custom one may ignore it, so only what `query`
          # also holds is kept.
          if custom_find_record_method?
            in_query = query.where(model_class.primary_key => found.values.compact.map(&:id)).index_by(&:id)
            found.transform_values! { |record| record if in_query.key?(record&.id) }
          end

          ids.map { |id| found[id] }
        end

        def search_query
          search.dig(:query)
        end

        def fetch_search(key, record: nil)
          # self.class.fetch_search
          Avo::ExecutionContext.new(target: search[key], resource: self, record: record).handle
        end
      end

      delegate :context, to: ::Avo::Current
      delegate :name, to: :class
      delegate :singular_name, to: :class
      delegate :plural_name, to: :class
      delegate :underscore_name, to: :class
      delegate :to_param, to: :class
      delegate :find_record, :find_records, to: :class
      delegate :model_key, to: :class
      delegate :translation_key, to: :class
      delegate :tab, to: :items_holder

      def index_view_lazy_loading?
        self.class.index_view_loading.to_s == "lazy"
      end

      def index_view_frame
        "#{model_key}_index"
      end

      def index_refresh_milliseconds(parent_record: nil, parent_resource: nil)
        every = Avo::ExecutionContext.new(target: index_refresh_every, resource: self, parent_record:, parent_resource:).handle
        return if every.blank?

        milliseconds = every.in_milliseconds.round
        # A browser fires a timer longer than 2**31 - 1 ms (about 24 days) at once, so it would reload in a loop.
        [milliseconds, 2**31 - 1].min if milliseconds.positive?
      end

      def resource_name_for(association: nil)
        association.presence || model_key
      end

      # Set later, by memos and loaders. Declared in initialize, in one order, so a resource class keeps one instance
      # variable layout: past 8 layouts Ruby warns ("reached 8 shape variations") and reads them slower.
      LATER_INSTANCE_VARIABLES = %i[
        @items_holder @record_param @actions_loader @filters_loader @scopes_loader @component_field_lookups
        @visible_items_context @visible_items @available_view_types @view_type @custom_components @pagination_hash
        @pagination_type @row_controls_configurations @controls_placement
      ].freeze

      def initialize(record: nil, view: nil, user: nil, params: nil)
        @view = view.present? ? Avo::ViewInquirer.new(view) : nil
        @user = user.presence
        @params = params.presence || {}
        @record = record.presence
        LATER_INSTANCE_VARIABLES.each { |name| instance_variable_set(name, nil) }

        hydrate_model_with_default_values if @record && @view&.new?

        unless self.class.model_class.present?
          if model_class.present? && model_class.respond_to?(:base_class)
            self.class.model_class = model_class.base_class
          end
        end
      end

      def detect_fields
        request_view = @view
        self.items_holder = Avo::Resources::Items::Holder.new(parent: self)

        # A save declares the fields of the form it submits, so `disabled: view.edit?` in `fields` holds on the update
        @view = @view&.submitted_form

        # Used in testing to replace items
        if temporary_items.present?
          instance_eval(&temporary_items)
        else
          fetch_fields
        end

        self
      ensure
        @view = request_view
      end

      # Renderable items for the resource view. Injects a header if none is
      # defined and wraps standalone field groups in a Panel + Card so they
      # render with the expected chrome at the top level.
      def get_items
        grouped_items = visible_items.slice_when do |prev, curr|
          is_standalone?(prev) != is_standalone?(curr)
        end.to_a.map do |group|
          {elements: group, is_standalone: is_standalone?(group.first)}
        end

        if items.none? { |item| item.is_header? }
          header = Avo::Resources::Items::Header.new
          hydrate_item header
          grouped_items.unshift({elements: [header], is_standalone: false})
        end

        grouped_items.select { |group| group[:is_standalone] }.each do |group|
          calculated_panel = Avo::Resources::Items::Panel.new
          hydrate_item calculated_panel

          card = Avo::Resources::Items::Card.new
          hydrate_item card
          card.items_holder.items = group[:elements]
          calculated_panel.items_holder.items = [card]

          group[:elements] = calculated_panel
        end

        grouped_items.flat_map { |group| group[:elements] }
      end

      unless defined? VIEW_METHODS_MAPPING
        VIEW_METHODS_MAPPING = {
          index: [:index, :display],
          show: [:show, :display],
          edit: [:edit, :form],
          update: [:edit, :form],
          new: [:new, :form],
          create: [:new, :form]
        }
      end

      def fetch_fields
        if view.preview?
          [:fields, :index_fields, :show_fields, :display_fields].each do |fields_method|
            send(fields_method) if respond_to?(fields_method)
          end

          return
        end

        possible_methods_for_view = VIEW_METHODS_MAPPING[view.to_sym]

        # Safe navigation operator is used because the view can be "destroy"
        possible_methods_for_view&.each do |method_for_view|
          return send(:"#{method_for_view}_fields") if respond_to?(:"#{method_for_view}_fields")
        end

        fields
      end

      def fetch_cards
        possible_methods_for_view = VIEW_METHODS_MAPPING[view.to_sym]

        possible_methods_for_view&.each do |method_for_view|
          return send(:"#{method_for_view}_cards") if respond_to?(:"#{method_for_view}_cards")
        end

        cards
      end

      def divider(**kwargs)
        entity_loader(:action).use({class: Divider, **kwargs}.compact)
      end

      # def fields / def cards
      [:fields, :cards].each do |method_name|
        define_method method_name do
          # Empty method
        end
      end

      [:action, :filter, :scope].each do |entity|
        plural_entity = entity.to_s.pluralize

        # def actions / def filters / def scopes
        define_method plural_entity do
          # blank entity method
        end

        # def action / def filter / def scope
        define_method entity do |entity_class, arguments: {}, icon: nil, default: nil|
          entity_loader(entity).use({class: entity_class, arguments: arguments, icon: icon, default: default}.compact)
        end

        # def get_actions / def get_filters / def get_scopes
        define_method :"get_#{plural_entity}" do
          return entity_loader(entity).bag if entity_loader(entity).present?

          # ex: @actions_loader = Avo::Loaders::ActionsLoader.new
          instance_variable_set(
            :"@#{plural_entity}_loader",
            "Avo::Loaders::#{plural_entity.humanize}Loader".constantize.new
          )

          send plural_entity

          entity_loader(entity).bag
        end

        # def get_action_arguments / def get_filter_arguments / def get_scope_arguments
        define_method :"get_#{entity}_arguments" do |entity_class|
          klass = send(:"get_#{plural_entity}").find { |entity| entity[:class].to_s == entity_class.to_s }

          raise "Couldn't find '#{entity_class}' in the 'def #{plural_entity}' method on your '#{self.class}' resource." if klass.nil?

          klass[:arguments]
        end
      end

      def find_action(action_id)
        actions = get_actions + Array(safe_call(:get_actions_from_custom_controls))

        actions
          .uniq { |action| action[:class].to_s }
          .find { |action| action[:class].to_s == action_id.to_s }
      end

      def hydrate(...)
        super

        if @record.present?
          hydrate_model_with_default_values if @view&.new?
        end

        self
      end

      def default_panel_name
        return @params[:related_name].capitalize if @params.present? && @params[:related_name].present?

        case @view.to_sym
        when :show
          record_title
        when :edit
          record_title
        when :new
          # upcase_first, not humanize: locales like de put the item first
          # ("%{item} hinzufügen"), so the sentence still needs its initial cased
          # while the interpolated name stays exactly as translated.
          t("avo.create_new_item", item: self.class.sentence_name).upcase_first
        end
      end

      # Returns the model class being used for this resource.
      #
      # We use the class method as a fallback but we pass it the record too so it can support the STI use cases
      # where we figure out the model class from that record.
      def model_class
        record_class = @record&.class

        self.class.model_class record_class: record_class
      end

      def record_title
        fetch_record_title.to_s
      end

      # Whether this resource may expose `attribute` inside a record title. Core always
      # answers true; a plugin that restricts what a user may reach overrides this and
      # answers from its own rules. That is what keeps a restricted attribute out of
      # global search results, breadcrumbs, record links and the association picker
      # without teaching each of those surfaces separately — they all render a title.
      #
      # Deliberately a question about one attribute rather than a field lookup: a bare
      # `Resource.new(record:)` is built once per option in a belongs_to lookup list, and
      # its items holder is empty until `detect_fields` runs, so resolving a title through
      # the field pipeline would both cost a detection per option and answer nothing on
      # the resources that never detect.
      def title_attribute_reachable?(attribute)
        true
      end

      # Whether a title block may run. Core always answers true; a plugin that restricts what a user may
      # reach overrides it, and the record is then named by its param.
      def title_block_runnable?
        true
      end

      def fetch_record_title
        return name if @record.nil?

        # Get the title from the record if title is not set, try to get the name, title or label, or fallback to the to_param
        return reachable_title_fallback || @record.to_param if title.nil?

        # If the title is a symbol, get the value from the record else execute the block/string
        case title
        when Symbol
          title_attribute_reachable?(title) ? @record.send(title) : @record.to_param
        when Proc
          return @record.to_param unless title_block_runnable?

          Avo::ExecutionContext.new(target: title, resource: self, record: @record).handle
        end
      end

      # Preserves the original `||` chain exactly — an unreachable candidate is skipped
      # the same way a blank one is.
      def reachable_title_fallback
        reachable_title_attribute(:name) ||
          reachable_title_attribute(:title) ||
          reachable_title_attribute(:label)
      end

      def reachable_title_attribute(attribute)
        return unless title_attribute_reachable?(attribute)

        @record.try(attribute)
      end

      def record_icon
        fetch_record_icon.to_s
      end

      def fetch_record_icon
        return icon if @record.nil?

        # Get the icon from the record if icon is not set
        return @record.try(:icon) if icon.nil?

        # If the icon is a symbol, get the value from the record else execute the block/string
        case icon
        when Symbol
          @record.send icon
        when Proc
          Avo::ExecutionContext.new(target: icon, resource: self, record: @record).handle
        end
      end

      def available_view_types
        @available_view_types ||= begin
          if self.class.view_types.present?
            return Array(
              Avo::ExecutionContext.new(
                target: self.class.view_types,
                resource: self,
                record: record
              ).handle
            )
          end

          view_types = [:table]

          view_types << :grid if self.class.grid_view.present?
          view_types << :map if map_view.present?

          view_types
        end
      end

      def attachment_fields
        get_field_definitions.select do |field|
          [Avo::Fields::FileField, Avo::Fields::FilesField].include? field.class
        end
      end

      # Every form param, mapped to the field that writes it: each non-computed field's params, and each
      # top-level `extra_params` name, which no field writes (nil). A field hidden from the form keeps its
      # params, as a resource tool can render it. When several fields take one param (a field declared
      # once per view), the one this form shows to this user writes it. `fields` narrows the candidates.
      def fields_by_param(fields = get_field_definitions)
        form = Avo::ViewInquirer.new(view).form?
        shown, hidden = fields.reject(&:computed).partition { |field| form && field.visible_in_view?(view:) && field.visible? }
        extra = Array.wrap(self.class.extra_params).select { |param| param.is_a?(Symbol) || param.is_a?(String) }

        # Shown fields last, so they win a param they share
        (hidden + shown)
          .flat_map { |field| flatten_keys(Array.wrap(field.to_permitted_param)).map { |param| [param.to_s, field] } }
          .to_h
          .merge(extra.to_h { |param| [param.to_s, nil] }) { |_param, field| field }
      end

      def fill_record(record, permitted_params, extra_params: [], fields: nil)
        fields_by_key = fields.present? ? fields_by_param(fields) : fields_by_param
        keys_by_field = fields_by_key.keys.group_by { |key| fields_by_key[key] }
        unresolved = []

        # Write each field once, whichever of its params arrived. A param left out keeps the record's current value,
        # except a polymorphic id, which its field keeps only under the current type.
        permitted_params.keys.filter_map { |key| fields_by_key[key.to_s] }.uniq.each do |field|
          left_out = keys_by_field[field].select { |key| !permitted_params.key?(key) && record.respond_to?(key) && key != field.try(:id_input_foreign_key) }
          params = permitted_params.reverse_merge(left_out.index_with { |key| record.public_send(key) })
          key = field.database_id.to_s

          record = field.fill_field record, key, params[key], params
        rescue Avo::Fields::BelongsToField::TargetNotFound => error
          # Raised once every field is filled, so the form that shows the error keeps the user's other edits
          unresolved << error
        end

        # Write the user configured extra params to the record
        if extra_params.present?
          # Pick only the extra params
          # params at this point are already permitted, only need the keys to access them
          extra_attributes = permitted_params.slice(*flatten_keys(extra_params))

          # Let Rails fill in the rest of the params
          record.assign_attributes extra_attributes
        end

        record = safe_call(:fill_nested_records, record:, permitted_params:) || record

        if unresolved.any?
          unresolved.first.field_ids = unresolved.map(&:field_id)
          raise unresolved.first
        end

        record
      end

      # On the resource so one that isn't backed by a model can build, save and delete its own records,
      # under any controller.
      def new_record = model_class.new

      def save_record(record) = record.save!

      def destroy_record(record) = record.destroy!

      def authorization(user: nil)
        current_user = user || Avo::Current.user
        Avo::Services::AuthorizationService.new(current_user, record || model_class, policy_class: authorization_policy)
      end

      def file_hash
        self.class.file_hash
      end

      def file_name
        @file_name ||= self.class.underscore_name.tr(" ", "_")
      end

      # The per-row part of the index cache key: the record, the resource and
      # policy files, and the parent record when rendered as an association.
      # Override it to fold in more of the record's own data (an association a
      # field displays, say). What varies per *viewer* belongs in `cache_context`.
      def cache_hash(parent_record)
        result = [record, file_hash]

        if parent_record.present?
          result << parent_record
        end

        result
      end

      # The per-request part of the index cache key — by default the current
      # user, locale and tenant (`config.index_cache_context`). Override it on a
      # resource whose lambdas read some other per-request dimension. It cannot
      # read the record: the view type resolves it once per request and reuses
      # it for every row.
      def cache_context
        Avo::ExecutionContext.new(target: Avo.configuration.index_cache_context, resource: self).handle
      end

      # The key a view type caches a row under. Composed rather than folded into
      # `cache_hash` so an app's `cache_hash` override keeps working and cannot
      # drop the viewer from the key. Pass `cache_context:` to reuse a context
      # already resolved for the request.
      def index_cache_key(parent_record, cache_context: self.cache_context)
        [*cache_hash(parent_record), *cache_context]
      end

      # We will not overwrite any attributes that come pre-filled in the record.
      def hydrate_model_with_default_values
        default_values = get_fields
          .select do |field|
            !field.computed && !field.is_a?(Avo::Fields::HeadingField)
          end
          .map do |field|
            value = field.value

            if field.type == "belongs_to"

              reflection = @record.class.reflect_on_association(@params[:via_relation]) if @params[:via_relation].present?

              if field.polymorphic_as.present? && field.types.map(&:to_s).include?(@params[:via_relation_class]) && @params[:via_record_id].present?
                # set the value to the actual record
                via_resource = Avo.resource_manager.get_resource_by_model_class(@params[:via_relation_class])
                value = via_resource.find_record(@params[:via_record_id]) if via_resource.present?
              elsif reflection.present? && reflection.foreign_key.present? && field.id.to_s == @params[:via_relation].to_s && @params[:via_record_id].present?
                resource = Avo.resource_manager.get_resource_by_model_class params[:via_relation_class]
                record = resource.find_record @params[:via_record_id], params: params if resource.present?
                id_param = reflection.options[:primary_key] || :id

                value = record.send(id_param) if record.present?
              end
            end

            [field, value]
          end
          .to_h
          .select do |_, value|
            value.present?
          end

        default_values.each do |field, value|
          field.assign_value record: @record, value: value
        end
      end

      def model_name
        model_class.model_name
      end

      def singular_model_key
        model_class.model_name.singular
      end

      def record_path
        resource_path(record: record, resource: self)
      end

      def records_path
        resources_path(resource: self)
      end

      def form_scope
        model_class.base_class.to_s.underscore.downcase
      end

      def has_record_id?
        record.present? && record_id.present?
      end

      def id_attribute
        :id
      end

      def record_id
        record.send(id_attribute)
      end

      def description_attributes
        {
          view: view,
          resource: self,
          record: record
        }
      end

      def description(additional_attributes = {})
        translated = t("#{translation_key}.description", default: nil)
        return translated if translated.present?

        super
      end

      def entity_loader(entity)
        instance_variable_get(:"@#{entity.to_s.pluralize}_loader")
      end

      def record_param
        @record_param ||= @record&.persisted? ? @record.to_param : nil
      end

      def custom_components
        @custom_components ||= Avo::ExecutionContext.new(
          target: components,
          resource: self,
          record: @record,
          view: @view
        ).handle.with_indifferent_access
      end

      def resolve_component(original_component)
        custom_components.dig(original_component.to_s)&.to_s&.safe_constantize || original_component
      end

      def get_external_link
        return if record.nil?
        # Skip only on the "create" form views where there's no saved record to
        # link to yet. Avoid `record.persisted?` here: non-ActiveRecord records
        # (e.g. API-backed resources) report `persisted? => false` and would
        # never render an external link.
        return if view&.new? || view&.create?

        Avo::Services::URIService.linkable(Avo::ExecutionContext.new(target: external_link, resource: self, record: record).handle)
      end

      def resource_type_array? = false

      def read_only_array? = false

      def sort_by_param
        available_columns = model_class.column_names

        if available_columns.include?(default_sort_column.to_s)
          default_sort_column
        elsif available_columns.include?("created_at")
          :created_at
        end
      end

      def sorting_supported? = true

      def inline_edit? = inline_edit.nil? ? Avo.configuration.inline_edit : inline_edit

      # Read from the edit form, not from the table, because a field can be declared once for each.
      def inline_editable_fields
        return [] if !inline_edit? || read_only_array?

        form = dup.tap { |form| form.view = Avo::ViewInquirer.new(:edit) }.detect_fields.hydrate(record:)

        form.visible_fields.select do |field|
          field.hydrate(record:)
          field.updatable && !field.is_readonly? && !field.computed && !field.is_a?(Avo::Fields::FrameBaseField)
        end
      end

      def inline_editable_ids
        return [] if !inline_edit?
        return [] unless [:edit, :update].all? { |action| authorization.authorize_action(action, raise_exception: false) }

        inline_editable_fields.map(&:id)
      end

      def view_type
        @view_type ||= if @params[:view_type].present?
          Avo::ViewInquirer.new(@params[:view_type])
        elsif available_view_types.size == 1
          Avo::ViewInquirer.new(available_view_types.first)
        else
          Avo::ViewInquirer.new(Avo::ExecutionContext.new(
            target: default_view_type || Avo.configuration.default_view_type,
            resource: self,
            view: @view
          ).handle)
        end
      end

      # Signed proof that this record's form drew an input for a field's param, as a resource tool does with
      # `avo_edit_field`. A save writes a param its form hides only when the form sent this proof along.
      def rendered_field_token(field)
        record_param = record.to_param if record.try(:persisted?)
        rendered_fields_verifier.generate(field.to_permitted_param.to_s, purpose: rendered_fields_purpose(record_param))
      end

      def rendered_params(tokens, record_param)
        Array.wrap(tokens).filter_map do |token|
          rendered_fields_verifier.verified(token.to_s, purpose: rendered_fields_purpose(record_param))
        end
      end

      private

      def flatten_keys(array)
        # [:fish_type, information: [:name, :history], reviews_attributes: [:body, :user_id]]
        # becomes
        # [:fish_type, :information, :reviews_attributes]
        array.flat_map do |item|
          case item
          when Hash
            item.keys
          else
            item
          end
        end
      end

      def rendered_fields_verifier
        Rails.application.message_verifier("avo/rendered_fields")
      end

      # A proof names its record by the param in the form's URL, not by the stored one, which an edit can change
      # before the save. `to_s`: a resource's `name` is translated.
      def rendered_fields_purpose(record_param)
        [self.class.to_s, *record_param].join("/")
      end
    end
  end
end
