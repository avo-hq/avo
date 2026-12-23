module Avo
  module TurboStreamActionsHelper
    def avo_download(content:, filename:)
      turbo_stream_action_tag :download, content: content, filename: filename
    end

    def avo_flash_alerts
      turbo_stream_action_tag :append,
        target: "alerts",
        template: @view_context.render(Avo::FlashAlertsComponent.new(flashes: @view_context.flash.discard))
    end

    def avo_close_modal
      turbo_stream_action_tag :replace,
        target: Avo::MODAL_FRAME_ID,
        template: @view_context.turbo_frame_tag(Avo::MODAL_FRAME_ID)
    end

    def avo_turbo_reload
      turbo_stream_action_tag :turbo_reload
    end

    # Unlike turbo-rails' own `refresh`, sends no request id: Turbo ignores a refresh that came from its own request.
    # Always replaces, because a morph would empty the lazy frames that have loaded.
    def avo_page_refresh
      turbo_stream_action_tag :refresh, method: :replace, scroll: :preserve
    end

    # An app can redefine turbo_power's helpers on this shared builder, which sent every action to "/" in #5098.
    # These write turbo_power's tags themselves, so its JS stream actions, which Avo bundles, still handle them.
    def avo_redirect_to(url, **attributes)
      attributes = {url: url, turbo_action: "advance", **attributes}.transform_keys { |key| key.to_s.underscore.dasherize }

      turbo_stream_action_tag :redirect_to, **attributes
    end

    def avo_turbo_frame_set_src(id, src)
      turbo_stream_action_tag :turbo_frame_set_src, target: id, src: src
    end

    def avo_turbo_frame_reload(id)
      turbo_stream_action_tag :turbo_frame_reload, target: id
    end

    def avo_add_css_class(targets, classes)
      turbo_stream_action_tag :add_css_class, targets: targets, classes: classes
    end

    def avo_remove_css_class(targets, classes)
      turbo_stream_action_tag :remove_css_class, targets: targets, classes: classes
    end

    def avo_set_value(targets, value)
      turbo_stream_action_tag :set_value, targets: targets, value: value
    end

    # `target_name` and `frame_id` narrow the update to the field that opened the dialog: the input's name,
    # and the frame the dialog was opened in. Without them every field for `relation_name` is updated.
    def avo_update_belongs_to(relation_name:, target_record_id:, target_resource_label:, target_resource_class:, target_name: nil, frame_id: nil)
      turbo_stream_action_tag "update-belongs-to",
        data: {
          relation_name: relation_name,
          target_name: target_name,
          frame_id: frame_id,
          target_record_id: target_record_id,
          target_resource_label: target_resource_label,
          target_resource_class: target_resource_class
        }.compact
    end
  end
end
