module Avo
  class Configuration
    # Add-on gems register these with Avo.plugin_manager.register_configuration. Without the gem, a bare
    # NoMethodError on `config.audit_logging` reads like an Avo bug, so name the gem to install instead.
    ADD_ON_CONFIGURATIONS = {
      ai: "avo-ai",
      audit_logging: "avo-audit_logging",
      dynamic_filters: "avo-dynamic_filters",
      mcp_server: "avo-mcp_server",
      meta: "avo-meta",
      notifications: "avo-notifications"
    }.freeze

    attr_writer :app_name
    attr_writer :root_path
    attr_writer :cache_store
    attr_writer :logger
    attr_writer :turbo
    attr_writer :pagination
    attr_writer :explicit_authorization
    attr_writer :exclude_from_status
    attr_writer :persistence
    attr_writer :resource_row_controls_config
    attr_writer :hotkeys
    attr_writer :back_to_top
    attr_writer :associations
    attr_writer :map_view
    # When unset, Tailwind scans Rails.root.join("app"). Each entry is an absolute path or a path relative to Rails.root.
    attr_writer :tailwindcss_content_sources
    attr_accessor :timezone
    attr_accessor :per_page
    attr_accessor :per_page_steps
    attr_accessor :via_per_page
    attr_accessor :locale
    # true (every locale the app enables that Avo has translations for), false, or an array of locales.
    attr_accessor :locale_selector
    # Field labels fall back to the model's attribute translations (activerecord.attributes / attributes).
    attr_accessor :model_attribute_translations
    attr_accessor :currency
    # Default Luxon display formats for date, date_time, and time fields. A field's own `format:` wins.
    attr_accessor :date_format
    attr_accessor :date_time_format
    attr_accessor :time_format
    attr_reader :field_defaults
    attr_accessor :default_view_type
    attr_accessor :sticky_table_headers
    attr_accessor :license_key
    attr_accessor :authorization_methods
    attr_accessor :authenticate
    attr_accessor :current_user
    attr_accessor :id_links_to_resource
    attr_accessor :cache_resources_on_index_view
    attr_accessor :index_cache_context
    attr_accessor :context
    attr_accessor :hide_layout_when_printing
    attr_accessor :initial_breadcrumbs
    attr_accessor :home_path
    attr_accessor :search_debounce
    attr_accessor :view_component_path
    attr_accessor :display_license_request_timeout_error
    attr_accessor :run_community_admin_without_valid_license
    attr_accessor :current_user_resource_name
    attr_accessor :raise_error_on_missing_policy
    attr_accessor :global_search
    attr_accessor :buttons_on_form_footers
    attr_accessor :warn_on_unsaved_changes
    attr_accessor :main_menu
    attr_accessor :profile_menu
    attr_accessor :header_menu
    attr_accessor :model_resource_mapping
    attr_reader :resource_default_view
    attr_accessor :authorization_client
    attr_accessor :field_wrapper_layout
    attr_accessor :sign_out_path_name
    attr_accessor :resources
    attr_accessor :prefix_path
    attr_accessor :resource_parent_controller
    attr_accessor :default_url_options
    attr_accessor :click_row_to_view_record
    attr_accessor :inline_edit
    attr_accessor :density
    attr_accessor :alert_dismiss_time
    attr_accessor :is_admin_method
    attr_accessor :is_developer_method
    attr_accessor :search_results_count
    attr_accessor :first_sorting_option
    attr_accessor :column_names_mapping
    attr_accessor :column_types_mapping
    attr_accessor :model_generator_hook
    attr_accessor :send_metadata
    attr_accessor :use_stacked_fields
    attr_accessor :use_browser_timezone
    attr_accessor :default_editor_url
    attr_writer :body_classes
    attr_writer :sidebar
    attr_accessor :tailwindcss_integration_enabled
    attr_accessor :mount_lookbook

    unless defined?(CONTAINER_WIDTH_DEFAULTS)
      CONTAINER_WIDTH_DEFAULTS = {
        index: :lg,
        show: :md,
        new: :md,
        edit: :md,
        create: :md,
        update: :md
      }.freeze

      VALID_CONTAINER_WIDTHS = %i[full lg md sm].freeze

      # Avo 4.1 renamed the widths onto Tailwind's scale so the vocabulary matches
      # every other size option (`size: :sm`, `width: :xl`, ...). Note `:small`
      # maps to `:md`, not `:sm` — the rename kept the old width and freed the
      # narrower names. The old names still work and warn; drop them in Avo 5.
      DEPRECATED_CONTAINER_WIDTHS = {large: :lg, small: :md}.freeze

      CONTAINER_WIDTH_GROUPS = {
        forms: %i[new edit create update],
        display: %i[index show],
        single: %i[show new edit create update]
      }.freeze
    end

    # Single funnel for every container width that enters Avo — `config.container_width=`
    # and the controllers' `mark_container_width`. Unknown values pass through untouched
    # so each caller keeps raising its own ArgumentError.
    def self.normalize_container_width(value)
      replacement = DEPRECATED_CONTAINER_WIDTHS[value.respond_to?(:to_sym) ? value.to_sym : value]
      return value if replacement.nil?

      Avo.logger.warn "[Avo] Container width `:#{value}` is deprecated and will be removed in Avo 5. Use `:#{replacement}` instead."
      replacement
    end

    def container_width=(value)
      case value
      when NilClass
        @container_width = nil
      when Symbol
        value = self.class.normalize_container_width(value)
        raise ArgumentError, "Invalid container width: #{value}. Must be one of #{VALID_CONTAINER_WIDTHS}" unless VALID_CONTAINER_WIDTHS.include?(value)
        @container_width = CONTAINER_WIDTH_DEFAULTS.transform_values { value }
      when Hash
        valid_keys = CONTAINER_WIDTH_DEFAULTS.keys + CONTAINER_WIDTH_GROUPS.keys
        invalid_keys = value.keys.reject { |k| valid_keys.include?(k) }
        raise ArgumentError, "Invalid container width keys: #{invalid_keys}. Valid keys: #{valid_keys}" if invalid_keys.any?

        value = value.transform_values { |v| self.class.normalize_container_width(v) }

        invalid_values = value.values.reject { |v| VALID_CONTAINER_WIDTHS.include?(v) }
        raise ArgumentError, "Invalid container widths: #{invalid_values}" if invalid_values.any?

        # Expand group aliases first
        expanded_aliases = value
          .select { |k, _| CONTAINER_WIDTH_GROUPS.key?(k) }
          .each_with_object({}) do |(alias_key, width), result|
            CONTAINER_WIDTH_GROUPS[alias_key].each { |view| result[view] = width }
          end

        # Specific keys win over group aliases
        specific_keys = value.reject { |k, _| CONTAINER_WIDTH_GROUPS.key?(k) }

        @container_width = CONTAINER_WIDTH_DEFAULTS.merge(expanded_aliases).merge(specific_keys)
      end
    end

    def container_width
      @container_width || CONTAINER_WIDTH_DEFAULTS
    end

    # Options every field of a type starts with, keyed by the name passed to `as:`. A field's own options win.
    def field_defaults=(value)
      value = {} if value.nil?
      raise ArgumentError, "Invalid field defaults: #{value.inspect}. Must be a hash keyed by field type, like `{textarea: {rows: 3}}`" unless value.is_a?(Hash)

      invalid_types = value.reject { |_type, options| options.is_a?(Hash) }.keys
      raise ArgumentError, "Invalid field defaults for #{invalid_types}. Each field type takes a hash of options, like `{textarea: {rows: 3}}`" if invalid_types.any?

      @field_defaults = value.to_h { |type, options| [type.to_sym, options.symbolize_keys] }
    end

    def tailwindcss_content_sources
      if @tailwindcss_content_sources.nil?
        [Rails.root.join("app")]
      else
        Array(@tailwindcss_content_sources)
      end
    end

    def initialize
      @root_path = "/avo"
      @app_name = ::Rails.application.class.to_s.split("::").first.underscore.humanize(keep_id_suffix: true)
      @timezone = "UTC"
      @per_page = 24
      @per_page_steps = [12, 24, 48, 72]
      @via_per_page = 8
      @locale = nil
      @locale_selector = true
      @model_attribute_translations = true
      @currency = "USD"
      @date_format = "yyyy-LL-dd"
      @date_time_format = "yyyy-LL-dd TT"
      @time_format = "TT"
      @field_defaults = {}
      @default_view_type = :table
      @map_view = {}
      @license_key = nil
      @current_user = proc {}
      @authenticate = proc {}
      @explicit_authorization = true
      @authorization_methods = {
        index: "index?",
        show: "show?",
        edit: "edit?",
        new: "new?",
        update: "update?",
        create: "create?",
        destroy: "destroy?"
      }
      @id_links_to_resource = false
      @cache_resources_on_index_view = Avo::PACKED
      # Everything an index row's cache key varies by besides the record. Field
      # `visible:` lambdas, computed fields, grid cards and the row controls all
      # read the current user, so the user is in the key by default — the record,
      # not its id, so editing a user's roles busts their rows too. Locale and
      # tenant are in for the same reason. Resolved through Avo::ExecutionContext,
      # once per request.
      @index_cache_context = -> { [current_user, I18n.locale, Avo::Current.tenant_id] }
      @persistence = {
        driver: nil,
        pagination: true,
        filters: true,
        sorting: true,
        selection: true
      }
      @context = proc {}
      @initial_breadcrumbs = proc {
        add_breadcrumb title: I18n.t("avo.home").humanize, path: avo.root_path, icon: "tabler/outline/home"
      }
      @hide_layout_when_printing = false
      @home_path = nil
      @search_debounce = 300
      @view_component_path = "app/components"
      @display_license_request_timeout_error = true
      @run_community_admin_without_valid_license = false
      @current_user_resource_name = "user"
      @raise_error_on_missing_policy = false
      @buttons_on_form_footers = false
      @warn_on_unsaved_changes = true
      @main_menu = nil
      @profile_menu = nil
      @header_menu = nil
      @model_resource_mapping = {}
      @resource_default_view = Avo::ViewInquirer.new("show")
      @authorization_client = :pundit
      @field_wrapper_layout = :inline
      @resources = nil
      @resource_parent_controller = "Avo::ResourcesController"
      @cache_store = computed_cache_store
      @logger = default_logger
      @turbo = default_turbo
      @default_url_options = []
      @pagination = {}
      @click_row_to_view_record = true
      @inline_edit = false
      @density = :normal
      @alert_dismiss_time = 5000
      @is_admin_method = :is_admin?
      @is_developer_method = :is_developer?
      @search_results_count = 8
      @first_sorting_option = :desc # :desc or :asc
      @exclude_from_status = ["license_key"]
      @column_names_mapping = {}
      @column_types_mapping = {}
      @resource_row_controls_config = {}
      @hotkeys = {}
      @back_to_top = {}
      @sticky_table_headers = true
      @associations = {}
      @global_search = {
        enabled: true,
        navigation_section: true
      }
      @model_generator_hook = true
      @send_metadata = true
      @use_stacked_fields = false
      # Off in the test environment: the first-load cookie handshake soft-reloads
      # the page through Turbo, which races browser specs (stale nodes, doubled
      # requests). Apps can still opt in per example.
      @use_browser_timezone = !Rails.env.test?
      @default_editor_url = "cursor://file/%{path}"
      @sidebar = {}
      @body_classes = []
      @tailwindcss_integration_enabled = true
      @mount_lookbook = false
    end

    unless defined?(RESOURCE_ROW_CONTROLS_CONFIG_DEFAULTS)
      RESOURCE_ROW_CONTROLS_CONFIG_DEFAULTS = {
        placement: :right,
        float: false,
        show_on_hover: false
      }.freeze
    end

    unless defined?(HOTKEYS_DEFAULTS)
      HOTKEYS_DEFAULTS = {
        enabled: true,
        show_key_badges: true,
        bindings: {}
      }.freeze
    end

    # "Back to top" pill. `enabled` toggles it; `threshold` is how many pixels
    # the page must be scrolled down before it shows up.
    unless defined?(BACK_TO_TOP_DEFAULTS)
      BACK_TO_TOP_DEFAULTS = {
        enabled: true,
        threshold: 400
      }.freeze
    end

    # Sidebar.
    #
    # `toggle_visible` shows the navbar button that collapses the desktop
    # sidebar. On mobile the toggle is always visible regardless.
    #
    # `resizable` is the off-switch for the drag-to-resize handle. Drag-only
    # resizing is a known WCAG SC 2.5.7 (Dragging Movements) gap, so a host with
    # an AA/VPAT obligation can disable it entirely; when false the handle is
    # neither rendered nor wired up.
    #
    # `default_width` is where the desktop sidebar starts, in pixels, before the
    # user drags it. Only applies at >= lg: below that the sidebar is a
    # full-height overlay, and a wide configured value would cover a phone
    # screen, so the mobile default stays 256px regardless. It is absent here and
    # filled in by the #sidebar reader: SIDEBAR_WIDTH_DEFAULT (lib/avo.rb) isn't
    # defined yet when this constant is evaluated at require time.
    unless defined?(SIDEBAR_DEFAULTS)
      SIDEBAR_DEFAULTS = {
        toggle_visible: true,
        resizable: true
      }.freeze
    end

    # Global defaults for associations.
    #
    # `lookup_list_limit` caps how many records are listed in a belongs_to/attach
    # lookup before Avo shows the "more records available" notice.
    #
    # `frames` controls association turbo frames (has_one, has_many, habtm).
    # `loading` is the cold-start render mode when a field doesn't set its own
    # `loading:` — `:lazy` (loads on reveal) or `:manual` (placeholder + Load
    # button). `auto_load_for` is the manual memory window (see FrameLoadingMode).
    # Map view, and the `location`/`area` fields that render the same maps.
    #
    # `styles` is the light/dark pair Avo renders them with. `nil` resolves to
    # Mapbox when MAPBOX_ACCESS_TOKEN is set and to OpenFreeMap otherwise — pin
    # one with `:mapbox` / `:open_free_map`, or pass your own `{light:, dark:}`.
    # See Avo::MapStyles.
    unless defined?(MAP_VIEW_DEFAULTS)
      MAP_VIEW_DEFAULTS = {
        styles: nil
      }.freeze
    end

    unless defined?(ASSOCIATIONS_DEFAULTS)
      ASSOCIATIONS_DEFAULTS = {
        lookup_list_limit: 1000,
        frames: {
          loading: :lazy,
          # 15 minutes, in seconds. Kept as a literal (not `15.minutes`) because
          # this constant is evaluated at require time, before ActiveSupport's
          # `Integer#minutes` core extension is guaranteed to be loaded.
          auto_load_for: 15 * 60
        }
      }.freeze
    end

    def resource_row_controls_config
      RESOURCE_ROW_CONTROLS_CONFIG_DEFAULTS.merge @resource_row_controls_config
    end

    def hotkeys
      HOTKEYS_DEFAULTS.merge @hotkeys
    end

    def back_to_top
      BACK_TO_TOP_DEFAULTS.merge @back_to_top
    end

    def map_view
      MAP_VIEW_DEFAULTS.merge @map_view
    end

    def associations
      ASSOCIATIONS_DEFAULTS.deep_merge(@associations)
    end

    # Backward-compatible flat accessor — the canonical home is now
    # `config.associations[:lookup_list_limit]`.
    def associations_lookup_list_limit
      associations[:lookup_list_limit]
    end

    def associations_lookup_list_limit=(value)
      @associations[:lookup_list_limit] = value
    end

    # Authorization is enabled when:
    # (avo-authorization gem is installed) AND (authorization_client is NOT nil)
    def authorization_enabled?
      @authorization_enabled ||= Avo.plugin_manager.installed?("avo-authorization") && !authorization_client.nil?
    end

    def current_user_method(&block)
      @current_user = block if block.present?
    end

    def current_user_method=(method)
      @current_user = method if method.present?
    end

    def authenticate_with(&block)
      @authenticate = block if block.present?
    end

    def set_context(&block)
      @context = block if block.present?
    end

    def set_initial_breadcrumbs(&block)
      @initial_breadcrumbs = block if block.present?
    end

    def namespace
      if Avo.configuration.root_path.present?
        Avo.configuration.root_path.delete "/"
      else
        root_path.delete "/"
      end
    end

    def root_path
      return "" if @root_path === "/"

      @root_path
    end

    def appearance
      @appearance ||= Avo::Configuration::Appearance.new
    end

    def appearance=(options = {})
      @appearance = Avo::Configuration::Appearance.new(options)
    end

    def app_name
      Avo::ExecutionContext.new(target: @app_name).handle
    end

    def resource_default_view=(view)
      @resource_default_view = Avo::ViewInquirer.new(view.to_s)
    end

    def cache_store
      Avo::ExecutionContext.new(
        target: @cache_store,
        production_rejected_cache_stores: %w[ActiveSupport::Cache::MemoryStore ActiveSupport::Cache::NullStore]
      ).handle
    end

    # When not in production we'll just use the FileStore which is good enough.
    # When running in production we'll use Rails.cache if it's not ActiveSupport::Cache::MemoryStore or ActiveSupport::Cache::NullStore.
    # If it's one of rejected cache stores, we'll use the FileStore.
    # We decided against the MemoryStore in production because it will not be shared between multiple processes (when using Puma).
    def computed_cache_store
      file_store_instance = ActiveSupport::Cache.lookup_store(:file_store, Rails.root.join("tmp", "cache"))

      -> {
        if Rails.env.production?
          if Rails.cache.class.to_s.in?(production_rejected_cache_stores)
            file_store_instance
          else
            Rails.cache
          end
        else
          file_store_instance
        end
      }
    end

    def logger
      Avo::ExecutionContext.new(target: @logger).handle
    end

    def default_logger
      -> {
        file_logger = ActiveSupport::Logger.new(Rails.root.join("log", "avo.log"))

        file_logger.datetime_format = "%Y-%m-%d %H:%M:%S"
        file_logger.formatter = proc do |severity, time, progname, msg|
          "[Avo->] #{time}: #{msg}\n".tap do |i|
            puts i
          end
        end

        file_logger
      }
    end

    def turbo
      Avo::ExecutionContext.new(target: @turbo).handle
    end

    def exclude_from_status
      Avo::ExecutionContext.new(target: @exclude_from_status).handle
    end

    def default_turbo
      -> do
        {
          instant_click: true
        }
      end
    end

    def pagination
      Avo::ExecutionContext.new(target: @pagination).handle
    end

    def default_locale
      @locale || I18n.default_locale
    end

    # The locales the top-navbar language picker offers, as strings.
    #   true  -> the app's I18n.available_locales that Avo ships (or the app adds) an `avo` tree for, sorted by code
    #   false -> none
    #   array -> exactly those, in that order, minus any the app does not enable
    # Restricting to I18n.available_locales keeps I18n.with_locale from raising
    # InvalidLocale for a value that came from a cookie.
    def locale_selector_locales
      available = I18n.available_locales.map(&:to_s)

      case @locale_selector
      when true
        available.select { |locale| Avo::Locales.translated?(locale) }.sort
      when false, nil
        []
      else
        Array(@locale_selector).map(&:to_s).uniq.select { |locale| available.include?(locale) }
      end
    end

    # The picker only makes sense with a choice to make.
    def locale_selector_enabled?
      locale_selector_locales.size >= 2
    end

    # Known RTL (Right-to-Left) locale codes
    RTL_LOCALES = %w[ar he fa ur yi ps sd ku ckb ug dv].freeze unless defined?(RTL_LOCALES)

    # Check if the given locale is RTL
    def self.rtl_locale?(locale = I18n.locale)
      RTL_LOCALES.include?(locale.to_s.split("-").first.downcase)
    end

    # Check if the current locale is RTL
    def rtl?
      self.class.rtl_locale?(I18n.locale)
    end

    # Returns "rtl" or "ltr" based on current locale
    def text_direction
      rtl? ? "rtl" : "ltr"
    end

    def explicit_authorization
      Avo::ExecutionContext.new(target: @explicit_authorization).handle
    end

    def body_classes
      Avo::ExecutionContext.new(target: @body_classes).handle
    end

    # `default_width` is clamped into the same [SIDEBAR_WIDTH_MIN,
    # SIDEBAR_WIDTH_MAX] range the drag and the persisted cookie use — outside it
    # the sidebar would start at a width the handle cannot drag back to, and
    # aria-valuenow would sit outside its own declared min/max. Anything
    # unparseable falls back to the built-in default rather than clamping to the
    # minimum, so a typo does not silently ship a 200px sidebar. The bounds
    # constants stay private (lib/avo.rb): this hash is the only host-facing knob.
    def sidebar
      config = SIDEBAR_DEFAULTS.merge(@sidebar)
      width = Integer(config[:default_width], exception: false)&.clamp(SIDEBAR_WIDTH_MIN, SIDEBAR_WIDTH_MAX)

      config.merge(default_width: width || SIDEBAR_WIDTH_DEFAULT)
    end

    # Backward-compatible flat accessor — the canonical home is now
    # `config.sidebar[:toggle_visible]`.
    def sidebar_toggle_visible
      sidebar[:toggle_visible]
    end

    def sidebar_toggle_visible=(value)
      @sidebar[:toggle_visible] = value
    end

    def persistence
      Avo::ExecutionContext.new(target: @persistence).handle
    end

    def session_persistence_enabled?
      persistence[:driver] == :session
    end

    # Each kind of UI state (`pagination`, `filters`, `sorting`, `selection`) persists while the driver is on,
    # unless its key is set to false next to the driver.
    def persist?(key)
      session_persistence_enabled? && persistence.fetch(key, true) != false
    end

    def mount_avo_engines=(...)
      raise "'mount_avo_engines' option is now obsolete. \n" \
        "Please refer to the routing docs for the new mounting point: \n" \
        "https://docs.avohq.io/4.0/routing.html"
    end

    # Returns the Link items produced by evaluating the `header_menu` lambda.
    # Empty when unset or when avo-menu (which owns the DSL) isn't installed.
    def header_menu_items
      return [] if @header_menu.nil?
      return [] unless Avo.plugin_manager.installed?("avo-menu")

      Avo::Menu::Builder.parse_menu(&@header_menu).items.select do |item|
        item.is_a?(Avo::Menu::Link)
      end
    end

    # No respond_to_missing?: respond_to?(:audit_logging) must stay false so apps can check whether the gem is there.
    def method_missing(name, *args, &block) # standard:disable Style/MissingRespondToMissing
      namespace = name.to_s.delete_suffix("=")
      gem_name = ADD_ON_CONFIGURATIONS[namespace.to_sym]
      return super if gem_name.nil?

      raise NoMethodError.new(
        "`config.#{namespace}` is provided by the #{gem_name} gem, which is not installed. " \
        "Add `gem \"#{gem_name}\"` to your Gemfile, or remove these settings from config/initializers/avo.rb.",
        name
      )
    end
  end

  def self.configuration
    @configuration ||= Configuration.new
  end

  def self.configuration=(config)
    @configuration = config
  end

  def self.configure
    yield configuration
  end
end
