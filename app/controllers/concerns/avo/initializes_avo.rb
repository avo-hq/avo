module Avo
  module InitializesAvo
    include Avo::Concerns::SafeCall

    def init_app
      Avo::Current.context = context
      Avo::Current.user = _current_user
      Avo::Current.view_context = view_context
      safe_call(:before_init_app)
      Avo.init
      Avo::Current.locale = locale
      load_appearance_settings
      prepend_theme_view_path

      # Fire and forget HQ reporting
      # No request.ip: that is the visitor's address, which is personal data.
      request_info = {host: request.host, port: request.port}
      Thread.new { Avo::Services::HqReporter.report(request_info) }
    end

    def _current_user
      instance_eval(&Avo.configuration.current_user)
    end

    def context
      instance_eval(&Avo.configuration.context)
    end

    # Prepending per request, not at boot, makes a theme's views per user. Themes go ahead of app/views as the more
    # specific intent; an app customizes a themed partial by ejecting it (`avo:eject --partial :logo --theme <id>`).
    def prepend_theme_view_path
      paths = helpers.current_theme&.view_paths
      prepend_view_path paths.map(&:to_s) if paths.present?
    end

    def load_appearance_settings
      appearance = Avo.configuration.appearance

      return unless appearance.database_persistence? && appearance.load_settings_block.present?

      Avo::Current.appearance_settings = Avo::ExecutionContext.new(
        target: appearance.load_settings_block,
        current_user: _current_user
      ).handle
    end
  end
end
