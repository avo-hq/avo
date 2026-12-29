require "rails_helper"

RSpec.describe Avo::BacktraceAlertComponent, type: :component do
  it "shows the backtrace in valid markup, with a translated close button" do
    I18n.with_locale(:fr) { render_inline(described_class.new(backtrace: ["a.rb:1", "b.rb:2"])) }

    expect(page).to have_css "pre", text: "a.rb:1"
    expect(page).not_to have_css "p pre"
    expect(page).to have_css "button[aria-label='#{I18n.t("avo.close", locale: :fr)}']"
  end
end
