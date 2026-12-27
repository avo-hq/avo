require "rails_helper"

RSpec.describe "A menu with a search box", type: :system do
  let(:rows) { ":popover-open .dropdown-menu__list button" }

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

  it "keeps a mark that makes another letter, where it drops a Latin accent" do
    open_menu "Fruits"
    # Hiragana "kaki" and "gaki": the voiced mark is what makes the second one's first letter
    kaki, gaki = "\u304B\u304D", "\u304C\u304D"
    page.execute_script("const [first, second] = document.querySelectorAll('#{rows}'); first.textContent = '#{kaki}'; second.textContent = '#{gaki}'")

    find(":popover-open input").set(kaki.first)

    expect(page).to have_css(rows, count: 1)
    expect(page).to have_css(rows, text: kaki)
  end

  it "finds an item by its letters in order, only in a menu that asks for the looser match" do
    open_menu "Fruits, loose match"
    page.send_keys("bnn")
    expect(page).to have_css(rows, count: 1)
    expect(page).to have_css(rows, text: "Banana")

    open_menu "Fruits"
    page.send_keys("bnn")
    expect(page).to have_css(":popover-open", text: "No options available")
    expect(page).to have_no_css(rows)
  end
end
