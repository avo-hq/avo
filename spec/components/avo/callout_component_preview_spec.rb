require "rails_helper"

RSpec.describe CalloutComponentPreview, type: :component do
  it "renders the default preview" do
    render_preview(:default, from: described_class, params: {type: "warning", title: "Heads up"})

    expect(page).to have_css(".callout--warning .callout__title", text: "Heads up")
    %w[info success warning error].each { |type| expect(page).to have_css(".callout--#{type}") }
    expect(page).to have_css("a.callout--link")
  end
end
