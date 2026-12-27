require "rails_helper"

RSpec.describe "A menu with a search box and a footer", type: :system do
  it "moves from the search box to a lone result, not on to the footer's link" do
    visit "/admin/lookbook/preview/ui/dropdown/examples"
    all("button[aria-label='Fruits']").last.click
    expect(page).to have_css(":popover-open input:focus")

    page.send_keys("ban", :down)

    expect(page).to have_css(":popover-open button:focus", text: "Banana")
  end
end
