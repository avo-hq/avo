module Avo
  module Fields
    # The field can be in multiple scenarios where it needs different types of data and displays the state differently.
    # For example the non-polymorphic, non-searchable variant is the easiest to support. You only need to populate a simple select with the ID of the associated record and the list of records.
    # For the searchable polymorphic variant you need to provide the type of the association (Post, Project, Team), the label of the associated record ("Cool post title") and the ID of that record.
    # Furthermore, the way Avo works, it needs to do some queries on the back-end to fetch the required information.
    #
    # Field scenarios:
    # 1. Create new record
    #   List of records
    # 2. Create new record as association
    #   List of records, the ID
    # 3. Create new searchable record
    #   Nothing really. The records will be fetched from the search API
    # 4. Create new searchable record as association
    #   The associated record label and ID. The records will be fetched from the search API
    # 5. Create new polymorphic record
    #   Type & ID
    # 6. Create new polymorphic record as association
    #   Type, list of records, and ID
    # 7. Create new polymorphic searchable record
    #   Type, Label and ID
    # 8. Create new polymorphic searchable record as association
    #   Type, Label and ID
    # 9. Edit a record
    #   List of records & ID
    # 10. Edit a record as searchable
    #   Label and ID
    # 11. Edit a record as an association
    #   List and ID
    # 12. Edit a record as an searchable association
    #   Label and ID
    # 13. Edit a polymorphic record
    #   Type, List of records & ID
    # 14. Edit a polymorphic record as searchable
    #   Type, Label and ID
    # 15. Edit a polymorphic record as an association
    #   Type, List and ID
    # 16. Edit a polymorphic record as an searchable association
    #   Type, Label and ID
    # Also all of the above with a namespaced model `Course/Link`

    # Variants
    # 1. Select belongs to
    # 2. Searchable belongs to
    # 3. Select Polymorphic belongs to
    # 4. Searchable Polymorphic belongs to

    # Requirements
    # - list
    # - ID
    # - label
    # - Type
    # - foreign_key
    # - foreign_key for poly type
    # - foreign_key for poly id
    # - is_disabled?

    class BelongsToField < BaseField
      # A value that matches no record the field may attach, which a form shows on the field.
      # A RecordNotFound, so code that already rescues one keeps working.
      class TargetNotFound < ActiveRecord::RecordNotFound
        attr_reader :field_id
        # This field and every other one the same fill could not resolve, so a form shows them all
        attr_accessor :field_ids

        def initialize(message, model, id, field_id:)
          @field_id = field_id
          @field_ids = [field_id]
          super(message, model, nil, id)
        end
      end

      include Avo::Fields::Concerns::IsSearchable
      include Avo::Fields::Concerns::UseResource

      attr_accessor :target

      attr_reader :polymorphic_as
      attr_reader :types # for Polymorphic associations
      attr_reader :allow_via_detaching
      attr_reader :attach_scope
      attr_reader :polymorphic_help
      attr_reader :link_to_record
      attr_reader :link_to_child_resource
      attr_reader :link_on_index

      def initialize(id, **args, &block)
        super

        @searchable = (args[:searchable] == true || args[:searchable].is_a?(Hash)) ? args[:searchable] : false
        @polymorphic_as = args[:polymorphic_as]
        @types = args[:types]
        @relation_method = attribute_id.to_s.parameterize.underscore
        @allow_via_detaching = args[:allow_via_detaching] == true
        @attach_scope = args[:attach_scope]
        @polymorphic_help = args[:polymorphic_help]
        @target = args[:target]
        @use_resource = args[:use_resource] || nil
        @can_create = args[:can_create].nil? || args[:can_create]
        @link_to_record = args[:link_to_record].present? ? args[:link_to_record] : false
        @link_to_child_resource = args[:link_to_child_resource]
        add_boolean_prop args, :link_on_index, true

        # Memoized later; declared now for one instance variable layout (see BaseField::LATER_INSTANCE_VARIABLES)
        @foreign_key = @target_resource = @lookup_lists = nil
      end

      # The options can depend on the record, and nested forms hydrate one field with many records
      def hydrate(...)
        @lookup_lists = nil

        super
      end

      def default_placeholder
        I18n.t("avo.choose_an_option")
      end

      def value
        if is_polymorphic?
          # Get the value from the pre-filled association record
          super(polymorphic_as)
        else
          # Get the value from the pre-filled association record
          super(@relation_method)
        end
      end

      # The value
      def field_value
        value.send(database_value)
      rescue
        nil
      end

      # What the user sees in the text field
      def field_label
        label
      end

      def options
        values_for_type
      end

      def values_for_type(model = nil)
        resource, records, _capped = lookup_list(model)

        records.map do |record|
          [resource.new(record: record).record_title, record.to_param]
        end
      end

      # True when there are more records than the select lists
      def lookup_list_capped?(model = nil)
        lookup_list(model).last
      end

      def database_value
        target_resource.id
      rescue
        nil
      end

      def type_input_foreign_key
        if is_polymorphic?
          "#{foreign_key}_type"
        end
      end

      def id_input_foreign_key
        if is_polymorphic?
          "#{foreign_key}_id"
        else
          foreign_key
        end
      end

      def is_polymorphic?
        polymorphic_as.present?
      rescue
        false
      end

      def foreign_key
        @foreign_key ||= if polymorphic_as.present?
          polymorphic_as
        elsif @record.present?
          get_model_class(@record).reflections[@relation_method].foreign_key
        elsif @resource.present? && @resource.model_class.reflections[@relation_method].present?
          @resource.model_class.reflections[@relation_method].foreign_key
        end
      end

      def reflection_for_key(key)
        get_model_class(get_record).reflections[key.to_s]
      rescue
        nil
      end

      # Get the model reflection instance
      def reflection
        reflection_for_key(attribute_id)
      rescue
        nil
      end

      def relation_model_class
        @resource.model_class
      end

      def label
        return if target_resource.blank?
        target_resource.new(record: value)&.record_title
      end

      def to_permitted_param
        if polymorphic_as.present?
          return [:"#{polymorphic_as}_type", :"#{polymorphic_as}_id"]
        end

        foreign_key.to_sym
      end

      def fill_field(record, key, value, params)
        return record unless record.methods.include? key.to_sym

        if polymorphic_as.present?
          valid_model_class = valid_polymorphic_class params[:"#{polymorphic_as}_type"]

          # A type sent without its id keeps the current record. A new type can't take the current id, which names a record only
          # under its own type. With no current id (a create through a parent fills it in later), the type is set as before.
          if valid_model_class.present? && !params.key?(id_input_foreign_key)
            return record if valid_model_class.to_s == record.public_send(type_input_foreign_key)

            if record.public_send(id_input_foreign_key).present?
              raise TargetNotFound.new("Couldn't find #{valid_model_class} without #{id_input_foreign_key}", valid_model_class.name, nil, field_id: id)
            end
          end

          record.send(:"#{polymorphic_as}_type=", valid_model_class)

          # If the type is blank, reset the id too.
          id_from_param = params["#{polymorphic_as}_id"]

          if valid_model_class.blank? || id_from_param.blank?
            record.send(:"#{polymorphic_as}_id=", nil)
          else
            target = target_resource(record:, polymorphic_model_class: value.safe_constantize)
            record_id = find_target!(target, record, id_from_param).id

            record.send(:"#{polymorphic_as}_id=", record_id)
          end
        else
          target = target_resource(record:)
          record_id = if value.blank?
            value
          else
            find_target!(target, record, value).send(reflection.association_primary_key)
          end

          record.send(:"#{key}=", record_id)
        end

        record
      end

      def valid_polymorphic_class(possible_class)
        types.find do |type|
          type.to_s == possible_class.to_s
        end
      end

      def database_id
        # If the field is a polymorphic value, return the polymorphic_type as key and pre-fill the _id in fill_field.
        return :"#{polymorphic_as}_type" if polymorphic_as.present?

        foreign_key
      rescue
        attribute_id
      end

      def target_resource(record: @record, polymorphic_model_class: value&.class)
        # Each polymorphic type has its own resource, so that answer can't be memoized
        if is_polymorphic? && use_resource.blank?
          return polymorphic_model_class.present? ? get_resource_by_model_class(polymorphic_model_class) : nil
        end

        @target_resource ||= if use_resource.present?
          use_resource
        else
          reflection_key = polymorphic_as || attribute_id

          reflection_object = get_model_class(record).reflect_on_association(reflection_key)

          if (link_to_child_resource || @resource&.link_to_child_resource) && value.present?
            get_resource_by_model_class(value.class.to_s)
          elsif reflection_object.klass.present?
            get_resource_by_model_class(reflection_object.klass.to_s)
          elsif reflection_object.options[:class_name].present?
            get_resource_by_model_class(reflection_object.options[:class_name])
          else
            App.get_resource_by_name reflection_key
          end
        end
      end

      def get_record
        @record || @resource.record
      end

      def default_name
        return polymorphic_as.to_s.humanize if polymorphic_as.present?

        super
      end

      def index_link_to_resource
        if @link_to_record.present?
          @resource
        else
          target_resource
        end
      end

      def index_link_to_record
        if @link_to_record.present?
          get_record
        else
          value
        end
      end

      # field :user, as: :belongs_to, can_create: true
      # Only can create when:
      #   - `can_create: true` option is present
      #   - target resource's policy allow creation (UserPolicy in this example)
      def can_create?(final_target_resource = target_resource)
        @can_create && final_target_resource.authorization.authorize_action(:create, raise_exception: false)
      end

      # The select is named after the foreign key, so the label has to be too.
      def form_field_label
        id_input_foreign_key
      end

      def polymorphic_form_field_label
        "#{id}_type"
      end

      # When displayed inside a has_one/has_many reflection, hide this field if it
      # points back to the parent record (i.e., it is the inverse of the reflection).
      # This mirrors the filtering logic in Avo::Concerns::HasItems#get_fields.
      def visible_in_reflection?(reflection = nil)
        return true if reflection.nil?
        return true unless respond_to?(:foreign_key)
        return true unless reflection.inverse_of.present?
        return true unless reflection.inverse_of.respond_to?(:foreign_key)

        inverse_fk = reflection.inverse_of.foreign_key
        self_fk = is_polymorphic? ? self.reflection&.foreign_key : foreign_key

        inverse_fk != self_fk
      end

      private

      # Whether the finder raises (`find`) or answers nil (`find_by`), the field raises TargetNotFound
      def find_target!(target, record, id)
        target.find_record(id, query: scoped_target_query(target, record, for_find: true)) || raise(ActiveRecord::RecordNotFound)
      rescue ActiveRecord::RecordNotFound
        raise TargetNotFound.new("Couldn't find #{target.model_class.name} with '#{id}'", target.model_class.name, id, field_id: self.id)
      end

      # The records the select lists, capped at the lookup limit. The current value is
      # always among them, even when it's past the limit, so the select shows it selected.
      def lookup_list(model = nil)
        @lookup_lists ||= {}
        @lookup_lists[model] ||= begin
          resource = model.present? ? Avo.resource_manager.get_resource_by_model_class(model) : target_resource
          lookup_list_limit = Avo.configuration.associations[:lookup_list_limit]

          records = scoped_target_query(resource, get_record).all.limit(lookup_list_limit + 1).to_a
          capped = records.size > lookup_list_limit
          records = records.first(lookup_list_limit)

          current = value if value.present? && (model.blank? || value.is_a?(model))
          records.unshift(current) if current.present? && records.exclude?(current)

          [resource, records, capped]
        end
      end

      def scoped_target_query(resource, parent_record, for_find: false)
        resource_class = resource.is_a?(Class) ? resource : resource.class
        query = for_find ? resource_class.find_scope : resource_class.query_scope

        return query if attach_scope.blank?

        Avo::ExecutionContext.new(target: attach_scope, query: query, parent: parent_record).handle
      end

      def get_model_class(record)
        if record.nil?
          @resource.model_class
        elsif record.instance_of?(Class)
          record
        else
          record.class
        end
      end
    end
  end
end
