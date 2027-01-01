module Avo
  # = Avo Execution Context
  #
  # The ExecutionContext class is used to evaluate blocks in isolation.
  class ExecutionContext
    include Avo::Concerns::HasHelpers

    attr_accessor :target, :context, :params, :view_context, :current_user, :request, :include, :main_app, :avo, :locale

    delegate_missing_to :@view_context

    # Every key Avo and its add-ons pass, declared in one order so contexts share one instance variable layout. Ruby
    # warns past 8 layouts ("reached 8 shape variations"). A key missing here still works; it only adds a layout.
    INSTANCE_VARIABLES = %i[
      @context @params @view_context @current_user @request @include @main_app @avo @locale @helpers
      @action @arguments @default_content @direction @field @file @form @id @index_query @key
      @loading_type @model_class @page @pagy @parent @parent_record @parent_resource @per_page
      @production_rejected_cache_stores @q @query @record @resource @resources @settings @value @view @view_type
      @activity_class @card @condition @dashboard @feedback @filter @filter_param @filterable_field @headers
      @options @parsed_params @payload @query_builder @raw_response @records @response @result_data @scope @search_type
    ].freeze

    def initialize(**args)
      # If target doesn't respond to call, we don't need to initialize the others attr_accessors.
      return unless (@target = args[:target]).respond_to? :call

      INSTANCE_VARIABLES.each { |name| instance_variable_set(name, nil) }

      args.except(:target).each do |key, value|
        singleton_class.class_eval { attr_accessor key }
        instance_variable_set(:"@#{key}", value)
      end

      # Set defaults on not initialized accessors
      @context ||= Avo::Current.context
      @current_user ||= Avo::Current.user
      @params ||= Avo::Current.params
      @request ||= Avo::Current.request
      @view_context ||= Avo::Current.view_context
      @locale ||= Avo::Current.locale
      @main_app ||= @view_context&.main_app
      @avo ||= @view_context&.avo
    end

    delegate :result, to: :card
    delegate :authorize, to: Avo::Services::AuthorizationService

    # In a search block: query.ransack(compile_ransack_attributes_for(Post)).result
    # Only use this when every allowed text column is safe to expose to search.
    def compile_ransack_attributes_for(model)
      attributes = model.ransackable_attributes.map(&:to_s)
      postgresql = model.connection_pool.with_connection do |connection|
        defined?(ActiveRecord::ConnectionAdapters::PostgreSQLAdapter) && connection.is_a?(ActiveRecord::ConnectionAdapters::PostgreSQLAdapter)
      end
      predicate = postgresql ? "i_cont" : "cont"
      predicates = {m: "or"}
      model.columns.each do |column|
        next unless attributes.include?(column.name) && [:string, :text, :citext].include?(column.type)
        next if column.respond_to?(:array) && column.array

        predicates[:"#{column.name}_#{predicate}"] = q
      end
      raise ArgumentError, "#{model} has no Ransack-searchable text columns" if predicates.size == 1

      predicates
    end

    # A context given modules through +include:+ is an instance of a subclass that includes them, built once per
    # list. Including them into this class would hand them to every context that comes after.
    def self.new(**args)
      modules = Array(args[:include]).reject { |mod| self <= mod }
      return super if modules.empty?

      including(modules).new(**args)
    end

    def self.including(modules)
      (@including ||= Concurrent::Map.new).compute_if_absent(modules) do
        context_class = self
        overlap = modules.flat_map { |mod| mod.instance_methods + mod.private_instance_methods } &
          (instance_methods(false) + private_instance_methods(false))

        Class.new(self) do
          modules.each { |mod| include mod }

          # A module must not replace the context's own methods (a host helper's +current_user+, a field concern's
          # +initialize+), and in a subclass it sits above them, so they go back on top.
          overlap.each do |name|
            define_method(name, context_class.instance_method(name))
            private name if context_class.private_method_defined?(name)
          end
        end
      end
    end

    # Executes the target and returns the result.
    # It takes in a target which usually is a block. If it's something else, it will return it.
    #
    # It automatically has access to the view context, current user, request, main app, avo, locale, and params.
    # It also has a +delegate_missing_to+ which allows it to delegate missing methods to the view context for a more natural experience.
    # You may pass extra arguments to the initialize method to have them available in the block that will be executed.
    # You may pass extra modules through +include:+ to make their methods available to the block.
    #
    # ==== Examples
    #
    # ===== Normal use
    #
    #   Avo::ExecutionContext.new(target: -> { "Hello, world!" }).handle
    #   => "Hello, world!"
    #
    # ===== Providing a record
    #
    #   Avo::ExecutionContext.new(target: -> { record.name }, record: @record).handle
    #   => "John Doe"
    #
    # ===== Providing a module
    #
    # This will include the SanitizeHelper module in the class and so have the +sanitize+ method available.
    #
    #   Avo::ExecutionContext.new(target: -> { sanitize "<script>alert('be careful');</script>#{record.name}" } record: @record, include: [ActionView::Helpers::SanitizeHelper]).handle
    #   => "John Doe"
    def handle
      target.respond_to?(:call) ? instance_exec(&target) : target
    end
  end
end
