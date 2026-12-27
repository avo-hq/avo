module Avo
  module ApplicationHelper
    include Avo::ResourcesHelper
    include Avo::SummaryChartHelper

    def ui = Avo::UIInstance

    # Tooltips are text unless the value is a safe string. The browser decodes `title` once before Tippy
    # reads it, so a safe string needs `to_str` to get its own layer of escaping, or its escaped text goes live.
    def self.avo_tooltip_attributes(value)
      return {title: nil, data: {}} if value.blank?
      return {title: value, data: {tippy: :tooltip}} unless value.is_a?(ActiveSupport::SafeBuffer)

      {title: value.to_str, data: {tippy: :tooltip, "tippy-allowHTML": true}}
    end

    def avo_tooltip_attributes(value) = ApplicationHelper.avo_tooltip_attributes(value)

    # Derived from the deferred URL, so the memory is per record and association/tab; hashed to stay short and
    # cookie-safe. manual_frame_controller.js writes the same name client-side on a successful load.
    def manual_frame_cookie_name(url)
      "amf_#{Digest::MD5.hexdigest(url.to_s)}"
    end

    # Presence-based: the cookie's max-age drops it when the window lapses, and each remembered render refreshes it so
    # the window slides. Plain `loading: :manual` frames (no `auto_load_for`) return false and touch nothing.
    def manual_frame_remembered?(url, auto_load_for)
      return false if auto_load_for.blank?

      name = manual_frame_cookie_name(url)
      return false if readable_cookie(name).blank?

      cookies[name] = {value: "1", path: "/", max_age: auto_load_for.to_i, same_site: :lax}
      true
    end

    # URL helpers raise UrlGenerationError on a blank filename (the route needs a :filename segment), so a synthetic
    # one keeps attach mode's URL routable; nil only when generation fails for another reason.
    def safe_blob_url(blob)
      if blob.filename.to_s.blank?
        main_app.rails_service_blob_url(blob.signed_id, routable_blob_filename(blob))
      else
        main_app.url_for(blob)
      end
    rescue ActionController::UrlGenerationError
      nil
    end

    def safe_blob_path(blob)
      if blob.filename.to_s.blank?
        main_app.rails_service_blob_path(blob.signed_id, routable_blob_filename(blob))
      else
        main_app.rails_blob_path(blob)
      end
    rescue ActionController::UrlGenerationError
      nil
    end

    # Rails raises for a row whose class the app has removed, where a deleted record is only nil.
    def media_library_record(attachment) = (attachment.record if attachment.record_type.safe_constantize)

    # `Post "Hello world"`, or `Post #12` like the Attached to list when the record is gone or has no resource.
    def media_library_record_label(attachment)
      return "a record you can't open" unless Avo::MediaLibrary::Access.allows?(attachment, :show)

      record = media_library_record(attachment)
      resource_class = record && Avo.resource_manager.get_resource_by_model_class(record.class)
      return "#{attachment.record_type} ##{attachment.record_id}" if resource_class.nil?

      title = resource_class.new(record: record).record_title.presence
      title ? %(#{record.model_name.human} "#{title}") : "#{record.model_name.human} ##{record.to_param}"
    end

    def media_library_delete_confirmation(blob)
      labels = blob.attachments.map { |attachment| media_library_record_label(attachment) }
      return "Are you sure you want to delete this file?" if labels.empty?

      shown = labels.first(3)
      shown << "#{labels.size - 3} more" if labels.size > 3
      # The labels go last, unpunctuated, because a title can end in its own period inside the quotes.
      "Are you sure? Deleting this file also removes it from #{shown.to_sentence}"
    end

    # How much of a text blob the Media Library preview reads from storage at once.
    MEDIA_LIBRARY_TEXT_PREVIEW_BYTES = 1.megabyte

    # Read server-side because Active Storage serves text/* as a download, so it can't be framed. nil when there is
    # nothing to show (not text, empty, or missing in storage).
    def media_library_text_preview(blob, offset: 0)
      return unless blob.text? && blob.byte_size.positive?

      # Clamp the range: S3 answers a range past the end of the object with 416.
      offset = offset.to_i.clamp(0, blob.byte_size - 1)
      finish = [blob.byte_size, offset + MEDIA_LIBRARY_TEXT_PREVIEW_BYTES].min
      text = blob.service.download_chunk(blob.key, offset...finish).force_encoding(Encoding::UTF_8)
      # Same-width replacements: the csv preview counts bytes to find where the
      # next page starts, so scrubbing must not change the length.
      text = text.scrub { |bytes| "?" * bytes.bytesize }
      # A cut-off read ends mid-line (and maybe mid-character); drop the partial line.
      text = text[0..text.rindex("\n")] if finish < blob.byte_size && text.include?("\n")
      text
    rescue ActiveStorage::FileNotFoundError
      nil
    end

    # The byte cap alone doesn't bound the table: a megabyte of narrow rows is 100k rows and 300k DOM nodes, which
    # takes the browser seconds to lay out.
    MEDIA_LIBRARY_CSV_PREVIEW_ROWS = 1000

    # [rows, bytes they took in `text`], or nil when it isn't CSV (the caller shows plain text). Storage reads byte
    # ranges, so the byte count lets "load more" start where this page ended instead of at the top.
    def media_library_csv_rows(text)
      csv = CSV.new(text, liberal_parsing: true)
      rows = []
      consumed = 0
      begin
        while rows.size < MEDIA_LIBRARY_CSV_PREVIEW_ROWS && (row = csv.shift)
          rows << row
          consumed += csv.line.bytesize
        end
      rescue CSV::MalformedCSVError
        # Usually the read ending inside a quoted multi-line field. Keep the rows
        # before it: the next page starts at the broken row and reads it whole.
      end

      [rows, consumed] if rows.any?
    end

    # HEIC and HEIF paint in Safari alone, TIFF and PSD nowhere. Not `web_image_content_types`: it picks a variant's
    # output format, and browsers render plenty it leaves out (AVIF always, WebP unless Rails 7.2 defaults load).
    UNRENDERABLE_IMAGE_CONTENT_TYPES = %w[image/heic image/heif image/tiff image/vnd.adobe.photoshop].freeze

    # A format the browser can't paint goes through a variant, which ActiveStorage renders as PNG. Everything else
    # serves the original, so apps without an image processor are unaffected.
    def safe_image_url(attachment)
      blob = attachment.try(:blob)

      if blob&.variable? && blob.content_type.in?(UNRENDERABLE_IMAGE_CONTENT_TYPES)
        safe_blob_representation_url(blob.variant({})) || main_app.url_for(attachment)
      else
        main_app.url_for(attachment)
      end
    end

    def safe_blob_representation_url(representation)
      blob = representation.blob

      if blob.filename.to_s.blank?
        main_app.rails_blob_representation_url(
          blob.signed_id,
          representation.variation.key,
          routable_blob_filename(blob)
        )
      else
        main_app.url_for(representation)
      end
    rescue ActionController::UrlGenerationError
      nil
    end

    def render_license_warning(title: "", message: "", icon: "exclamation")
      render partial: "avo/sidebar/license_warning", locals: {
        title: title,
        message: message,
        icon: icon
      }
    end

    def empty_state(**args)
      render Avo::EmptyStateComponent.new(**args)
    end

    def a_button(**args, &block)
      render Avo::ButtonComponent.new(is_link: false, **args) do
        capture(&block) if block.present?
      end
    end

    def a_link(path = nil, **args, &block)
      render Avo::ButtonComponent.new(path, is_link: true, **args) do
        capture(&block) if block.present?
      end
    end

    def button_classes(extra_classes = nil, color: nil, variant: nil, size: :md, active: false)
      classes = "inline-flex grow-0 items-center text-sm font-semibold leading-6 fill-current whitespace-nowrap transition duration-100 rounded-sm transform transition duration-100 active:translate-x-px active:translate-y-px cursor-pointer disabled:cursor-not-allowed #{extra_classes}"

      if color.present?
        if variant.present? && (variant.to_sym == :outlined)
          classes += " bg-white border"

          classes += " hover:border-#{color}-700 border-#{color}-500 text-#{color}-600 hover:text-#{color}-700 disabled:border-gray-300 disabled:text-gray-600"
        else
          classes += " text-white bg-#{color}-500 hover:bg-#{color}-600 disabled:bg-#{color}-300"
        end
      else
        classes += " text-gray-700 bg-white hover:bg-gray-100 disabled:bg-gray-300"
      end

      size = size.present? ? size.to_sym : :md
      classes += case size
      when :xs
        " p-2 py-1"
      when :sm
        " py-1 px-4"
      when :md
        " py-2 px-4"
      when :xl
        " py-3 px-4"
      else
        " p-4"
      end

      classes
    end

    def input_classes(extra_classes = "", has_error: false, size: :md)
      classes = ""
      classes += "input--size-#{size}" if [:sm, :md, :lg].include?(size)
      classes += " input-field--error" if has_error
      classes += " #{extra_classes}"
      classes.strip
    end

    def get_model_class(model)
      if model.instance_of?(Class)
        model
      else
        model.class
      end
    end

    def root_path_without_url
      "#{Avo.configuration.prefix_path}#{mount_path}"
    rescue
      Avo.configuration.root_path
    end

    def mount_path
      Avo::Engine.routes.find_script_name(params.permit!.to_h.symbolize_keys)
    end

    def decode_filter_params(encoded_params)
      Avo::Filters::BaseFilter.decode_filters(encoded_params)
    end

    def encode_filter_params(filter_params)
      Avo::Filters::BaseFilter.encode_filters(filter_params)
    end

    # The page's own params go along, so the filter's `visible`, `params` and `applied_filters` read there as they do here.
    def searchable_filter_path(filter)
      # Under `params:`, a page param named after a route option, like `script_name`, cannot point the search elsewhere.
      options = {
        filter_id: filter.class.to_param,
        params: request.query_parameters.merge(encoded_filters: encode_filter_params(@applied_filters))
      }

      filter_options_path(resource: @resource, parent_resource: @parent_resource, parent_record: @parent_record, related_name: params[:related_name], **options)
    end

    # On an association's table, the search runs under that table's own authorization.
    def filter_options_path(resource:, parent_resource: nil, parent_record: nil, related_name: nil, **options)
      if parent_record.present?
        avo.public_send(:"resources_#{parent_resource.route_key}_associations_filter_options_path", parent_record.to_param, related_name, options)
      else
        avo.public_send(:"resources_#{resource.route_key}_filter_options_path", options)
      end
    end

    # The wrapper of a <select> its user can type into. The select inside is the `searchable_select_target`.
    def searchable_select_data(label:, placeholder: t("avo.type_to_search"), search_url: nil)
      {
        controller: "searchable-select",
        searchable_select_label_value: label,
        searchable_select_placeholder_value: placeholder,
        searchable_select_remove_label_value: t("avo.remove_selection"),
        searchable_select_empty_label_value: t("avo.no_options_available"),
        searchable_select_more_label_value: t("avo.type_to_search"),
        searchable_select_search_url_value: search_url
      }
    end

    # The filter's loaded options, and any applied value that is not among them.
    def searchable_filter_options(filter, applied)
      selected = filter.selected_choices(applied)
      choices = filter.server_search? ? [] : filter.choices(filter.options)
      choices |= selected

      safe_join(
        choices.group_by { |choice| choice[:group] }.map do |group, grouped|
          options = options_for_select(grouped.map { |choice| [choice[:label], choice[:value]] }, selected.pluck(:value))
          group ? content_tag(:optgroup, options, label: group) : options
        end
      )
    end

    # Filter `options` map each id to its label. A Hash in place of a label is a group: its key labels an <optgroup>
    # and the Hash holds that group's own id => label options.
    def filter_options_for_select(options, selected)
      return options_for_select(options.invert, selected) if options.values.none?(Hash)

      safe_join(
        options.map do |key, value|
          if value.is_a?(Hash)
            content_tag :optgroup, options_for_select(value.invert, selected), label: key
          else
            options_for_select([[value, key]], selected)
          end
        end
      )
    end

    # The rows a select box needs to list the filter's `options`, counting each group's label as a row.
    def filter_options_rows(options)
      options.values.sum { |value| value.is_a?(Hash) ? value.size + 1 : 1 }
    end

    def number_to_social(number, start_at: 10_000)
      return number_with_delimiter(number) if number < start_at

      number_to_human(number,
        precision: 1,
        significant: false,
        round_mode: :down,
        format: "%n%u",
        units: {
          thousand: "K",
          million: "M",
          billion: "B"
        })
    end

    def frame_id(resource)
      ["frame", resource.model_name.singular, resource.record_param].compact.join("-")
    end

    # A theme's --chart-color-N wins over the Ruby palette. Ten slots, cycled the way chart_css_colors.js cycles them.
    def chart_color(index)
      colors = current_appearance.chart_colors
      "var(--chart-color-#{index % 10 + 1}, #{colors[index % colors.length]})"
    end

    def possibly_rails_authentication?
      defined?(Authentication) && Authentication.private_instance_methods.include?(:require_authentication) && Authentication.private_instance_methods.include?(:authenticated?)
    end

    def body_classes
      os_class = request.user_agent.to_s.include?("Mac") ? "os-mac" : "os-pc"

      view_class = if controller.class.superclass.to_s == "Avo::ResourcesController"
        case action_name.to_sym
        when :index
          "resource-index-view"
        when :show
          "resource-show-view"
        when :edit, :update
          "resource-edit-view"
        when :new, :create
          "resource-new-view"
        end
      end

      [os_class, view_class, *Array.wrap(Avo.configuration.body_classes)]
    end

    # Check if the current locale is RTL (Right-to-Left)
    def rtl?
      Avo.configuration.rtl?
    end

    # Returns "rtl" or "ltr" based on current locale
    def text_direction
      Avo.configuration.text_direction
    end

    def container_classes
      return "container-#{@container_size}" if @container_size.present?

      "container-#{Avo.configuration.container_width.fetch(@view&.to_sym, :lg)}"
    end

    # A return path is already a string, so nothing packs it and nothing is rebuilt from a link that comes back.
    RETURN_TO_SERIALIZER = ActiveSupport::MessageEncryptor::NullSerializer

    # encode & encrypt params
    def e(value)
      encrypted = Avo::Services::EncryptionService.encrypt(message: value, purpose: :return_to, serializer: RETURN_TO_SERIALIZER)
      Base64.urlsafe_encode64(encrypted, padding: false)
    end

    # decrypt & decode params
    def d(value)
      decoded = Base64.urlsafe_decode64(value.to_s)
      Avo::Services::EncryptionService.decrypt(message: decoded, purpose: :return_to, serializer: RETURN_TO_SERIALIZER)
    rescue
      nil
    end

    # Call it through `helpers.` so it is memoized and encrypted once per request, not once per row. Inside a turbo
    # frame the URL is the frame's, not the page's (a has_one edit returns to the parent page), so nothing is returned.
    def return_to_current_page
      return if request.query_parameters.key?("turbo_frame")

      @return_to_current_page ||= e(request.fullpath)
    end

    # Each belongs_to "Create new" dialog opens in a frame nested in the one below (modal_frame, modal_frame_nested,
    # ...). Any other frame (a tab, an association list) is not a modal level, so nothing is stacked on it.
    def current_modal_frame_id
      frame_id = turbo_frame_request_id.to_s

      frame_id if frame_id.match?(/\A#{Avo::MODAL_FRAME_ID}(_nested)*\z/o)
    end

    def wrap_in_modal(content)
      turbo_frame_tag Avo::MODAL_FRAME_ID do
        render(Avo::ModalComponent.new(width: :xl, body_class: "bg-application")) do |c|
          content
        end
      end
    end

    def editor_file_path(path)
      editor_url(Object.const_source_location(path.class.to_s)&.first)
    end

    def editor_url(path)
      Avo.configuration.default_editor_url.gsub("%{path}", path)
    end

    def render_header_menu_items
      items = Avo.configuration.header_menu_items
      return link_to(Avo.configuration.app_name, "/", target: :_blank) if items.blank?

      safe_join(items.map { |item|
        link_to(item.name, item.to_path,
          target: item.target,
          title: item.title,
          data: item.method ? {turbo_method: item.method} : nil)
      })
    end

    # Translates appearance UI strings with English fallback when the active locale
    # omits Avo 4 appearance keys. Returns plain text safe for HTML attributes.
    def avo_appearance_t(key, **options)
      full_key = "avo.appearance.#{key}"
      defaults = []
      defaults << I18n.t(full_key, locale: :en, raise: false) if I18n.locale != :en
      defaults << options[:default] if options.key?(:default)
      I18n.t(full_key, **options.except(:default), default: defaults.presence)
    end

    def appearance_neutral_labels(neutrals)
      neutrals.index_with { |theme| avo_appearance_t("neutrals_list.#{theme}", default: theme.capitalize) }
    end

    # Bounds for window.Avo.configuration, read by unqualified lexical lookup so the private_constant bounds stay
    # non-public API (see lib/avo.rb).
    def sidebar_width_min = SIDEBAR_WIDTH_MIN

    def sidebar_width_max = SIDEBAR_WIDTH_MAX

    # Already clamped into the bounds by Avo::Configuration.
    def sidebar_width_default = Avo.configuration.sidebar[:default_width]

    # nil when the host kept the starting width, so the pre-paint carrier emits nothing and the stylesheet's
    # --spacing(64) fallback stands, keeping the CSP surface and bytes at zero for everyone who never sets it.
    def custom_sidebar_width_default
      width = sidebar_width_default

      width unless width == SIDEBAR_WIDTH_DEFAULT
    end

    # Lock, then the user's pick (settings or the `avo.theme` cookie), then the default, then the first offered theme.
    # The cookie is user input, so a pick counts only when it names a theme both installed and offered.
    def current_theme
      return nil unless Avo.configuration.appearance.themes_enabled?
      return @current_theme if defined?(@current_theme)

      appearance = Avo.configuration.appearance
      manager = Avo.theme_manager

      @current_theme = if appearance.theme_locked?
        manager.find(appearance.theme) || manager.default
      else
        picked = appearance.database_persistence? ? Avo::Current.appearance_settings&.dig(:theme) : readable_cookie("#{Avo::COOKIES_KEY}.theme")
        picked = picked.to_s
        theme = manager.find(picked) if picked.match?(Avo::BaseTheme::ID_FORMAT) && manager.offered?(picked)
        theme || manager.default
      end
    end

    # Resolved without the theme's locks, so switching from a theme that owns its palette back to one that doesn't
    # restores the user's picks instead of the theme's forced values.
    def appearance_picks
      {scheme: picked_scheme, neutral: picked_neutral, accent: picked_accent}
    end

    # `config.appearance` with the theme's brand assets (logo, favicon, placeholder, chart colors) laid over it;
    # callers that only need policy keep reading Avo.configuration.appearance.
    def current_appearance
      @current_appearance ||= Avo::Configuration::ThemedAppearance.new(Avo.configuration.appearance, current_theme&.appearance || {})
    end

    def theme_fonts_url
      themes = Avo.configuration.appearance.theme_locked? ? [current_theme] : Avo.theme_manager.offered
      families = themes.compact.select(&:builtin?).flat_map(&:fonts).uniq
      return if families.empty?

      "https://fonts.googleapis.com/css2?#{families.map { |family| "family=#{family}" }.join("&")}&display=swap"
    end

    private

    # The signed_id is what Active Storage uses to locate the blob; the filename
    # segment is only required for routing, so a placeholder is fine when blank.
    def routable_blob_filename(blob)
      return blob.filename if blob.filename.to_s.present?

      extension = Rack::Mime::MIME_TYPES.invert[blob.content_type]
      extension = ".#{extension}" if extension.present? && !extension.start_with?(".")
      "attachment#{extension}"
    end

    def avo_field(type = nil, id = nil, as: nil, view: :show, form: nil, component_options: {}, **args, &block)
      if as.present?
        id = type
        type = as
      end
      field = Avo::Dsl::FieldParser.new(id: id, as: type.to_sym, form: form, view: view, **args, &block).parse.instance

      # Add the form record to the field so all fields have access to it.
      field.hydrate(record: form.object) if form.present?

      component = render field.component_for_view(view).new field: field, form: form, **component_options
      # Only the New or Edit form's own builder: a Show-page tool's form or a nested row must not unlock a field
      return component unless form && @resource.is_a?(Avo::Resources::Base) && @resource.view&.form? && field.view.form?
      return component unless form.object_name.to_s == @resource.form_scope && field.updatable

      # Before the field and marked hidden, so a container that separates its children does not count it as one
      hidden_field_tag("avo_rendered_fields[]", @resource.rendered_field_token(field), id: nil, hidden: true) + component
    end

    def avo_show_field(id, type = nil, view: :show, **args, &block)
      avo_field(id, type, **args, view: view, &block)
    end

    def avo_edit_field(id, type = nil, view: :edit, **args, &block)
      avo_field(id, type, **args, view: view, &block)
    end

    def html_theme_classes
      classes = []
      classes << current_theme.css_class if current_theme
      classes << "neutral-theme-#{current_neutral}" if current_neutral != "brand"
      classes << "accent-theme-#{current_accent}" if current_accent != "brand"

      case current_scheme
      when "dark" then classes << "dark" << "scheme-dark"
      when "light" then classes << "scheme-light"
      else classes << "scheme-auto"
      end

      classes
    end

    # Resizable sidebar (>= lg): the width the user dragged to, read from the
    # persistent `avo.sidebar.width` cookie and validated to a pixel Integer
    # within [SIDEBAR_WIDTH_MIN, SIDEBAR_WIDTH_MAX], or nil when the cookie is
    # absent or invalid. The pre-paint carrier (_sidebar_width_override.html.erb)
    # emits nothing when this is nil, so an existing user with no cookie keeps
    # today's 256px default (R9).
    #
    # R17 trust boundary. The cookie is user-controlled input, and not only by
    # the admin: a sibling subdomain, a plaintext MITM, or the host app can set
    # it too. Every guard here is load-bearing:
    #   - valid_encoding? — Rack can hand us a UTF-8-tagged String with invalid
    #     bytes (e.g. `avo.sidebar.width=%C3%28`); blank?/presence/match? then
    #     raise ArgumentError — a 500 on every admin page, settable remotely.
    #   - \A..\z, not ^..$ — line anchors accept "200\n<script>…"; \Z would allow
    #     a trailing newline too.
    #   - bytesize guard caps the work before the regex.
    # Deliberately NOT Integer(v, exception: false) (accepts "2_0_0", "+200",
    # " 200 ") and NOT bare to_i (nil.to_i -> 0 -> clamp -> 200 would ship a
    # 200px sidebar to every existing user; "٤٨٠".to_i is also 0).
    #
    # The invariant is a TYPE invariant: this returns an Integer or nil, never a
    # String — so there is no injection path even into the carrier's JS.
    def sidebar_width
      value = readable_cookie("#{Avo::COOKIES_KEY}.sidebar.width")
      return nil if value.blank?
      return nil if value.bytesize > 4
      return nil unless /\A\d+\z/.match?(value)

      value.to_i.clamp(SIDEBAR_WIDTH_MIN, SIDEBAR_WIDTH_MAX)
    end

    # All three dimensions resolve alike: the theme's lock (its stylesheet owns the dimension, so a stale pick must not
    # leak in), then the host's lock, the user's pick, the configured default.
    def current_neutral
      return "brand" if current_theme&.locks?(:neutral)

      picked_neutral
    end

    def current_accent
      return "brand" if current_theme&.locks?(:accent)

      picked_accent
    end

    def current_scheme
      return current_theme.scheme.to_s if current_theme&.forces_scheme?

      picked_scheme
    end

    # Rack hands over a cookie such as `theme=%C3%28` as a String with invalid UTF-8, and blank?/match? raise on it,
    # a 500 on every Avo page for anyone who can set a cookie on the domain. Read a cookie here before using it.
    def readable_cookie(name)
      value = cookies[name].to_s
      value if value.valid_encoding?
    end

    def picked_neutral
      appearance = Avo.configuration.appearance
      return appearance.neutral&.to_s || "brand" if appearance.neutral_locked?

      value = appearance.database_persistence? ? Avo::Current.appearance_settings&.dig(:neutral) : readable_cookie(:theme)
      value.presence || appearance.neutral&.to_s || "brand"
    end

    def picked_accent
      appearance = Avo.configuration.appearance
      return appearance.accent&.to_s || "brand" if appearance.accent_locked?

      value = appearance.database_persistence? ? Avo::Current.appearance_settings&.dig(:accent) : readable_cookie(:accent_color)
      value.presence || appearance.accent&.to_s || "brand"
    end

    def picked_scheme
      appearance = Avo.configuration.appearance
      return appearance.scheme.to_s if appearance.scheme_locked?

      value = appearance.database_persistence? ? Avo::Current.appearance_settings&.dig(:color_scheme) : readable_cookie(:color_scheme)
      value.presence || appearance.scheme.to_s
    end
  end
end
