class CalloutComponentPreview < ViewComponent::Preview
  # @param type select { choices: [info, success, warning, error] }
  # @param title text
  # @param body text
  # @param url text
  def default(type: :info, title: "Events are listed on the public calendar", body: "Event times are shown in UTC.", url: nil)
    render_with_template(
      template: "callout_component_preview/default",
      locals: {type:, title:, body:, url:}
    )
  end
end
