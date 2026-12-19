# frozen_string_literal: true

# Renders a `<turbo-frame>` with NO `src` that defers loading until the user
# clicks the "Load" button. Used by manual (`loading: :manual`) tabs and
# associations on Show pages.
#
# The frame carries the deferred URL in `data-manual-frame-url-value` for the
# `manual-frame` Stimulus controller, which sets the frame `src` on click and
# renders an inline error + Retry on failure. It is marked `data-manual-frame`
# as an identifying hook.
#
# States (single component, three states):
# - placeholder: title + a "Load <title>" button
# - loading: `Avo::LoadingComponent` spinner while the request is in flight
# - error: inline message + Retry
class Avo::ManualFrameComponent < Avo::BaseComponent
  # `auto_load_for` (seconds, sliding) and `cookie_name` come from the `manual_frame_*` helpers: a frame opened within
  # that window renders without the Load button. Both nil keep it a click-to-load placeholder on every visit.
  prop :frame_id, kind: :positional
  prop :deferred_url
  prop :title
  prop :description
  prop :auto_load_for
  prop :cookie_name
  prop :classes

  # Callers pass translated, display-ready text (field name, tab title). Never `humanize`, which mangles custom or
  # translated names ("Order Items" -> "Order items").
  def label
    @title.to_s
  end

  # "Load <title>", interpolated so the full phrase is translatable, matching
  # the codebase's `attach_item`/`create_new_item` convention.
  def load_label
    t("avo.load_item", item: label)
  end

  # The Retry button's aria-label: "Retry <title>" (the visible copy is just
  # "Retry"; the aria-label scopes it to this frame for screen readers).
  def retry_label
    t("avo.retry_item", item: label)
  end

  # Development only: a link to the deferred URL, so a developer can read the real error the inline error state
  # swallows. Mirrors the dev-only link in `avo/home/failed_to_load.html.erb`.
  def dev_details_note
    return unless Rails.env.development? && @deferred_url.present?

    helpers.tag.p(class: "manual-frame__error-note") do
      helpers.safe_join([
        "Follow ",
        helpers.link_to("this link", @deferred_url, target: "_blank", rel: "noopener", class: "manual-frame__error-link"),
        " for more details about the issue and how to fix it."
      ])
    end
  end
end
