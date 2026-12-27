require "rails_helper"

RSpec.describe "A menu with a search box", type: :system do
  def open_menu(label)
    visit "/admin/lookbook/preview/ui/dropdown/examples"
    all("button[aria-label='#{label}']").last.click
    expect(page).to have_css(":popover-open input:focus")
  end

  it "moves from the search box to a lone result, not on to the footer's link" do
    open_menu "Fruits"

    page.send_keys("ban", :down)

    expect(page).to have_css(":popover-open button:focus", text: "Banana")
  end

  it "finds an item by its letters in order, only in a menu that asks for the looser match" do
    open_menu "Fruits, loose match"
    page.send_keys("bnn")
    expect(page).to have_css(":popover-open button", count: 1, text: "Banana")

    open_menu "Fruits"
    page.send_keys("bnn")
    expect(page).to have_css(":popover-open", text: "No options available")
    expect(page).to have_no_css(":popover-open .dropdown-menu__list button")
  end
end
