require "rails_helper"

RSpec.describe "Color scheme", type: :system do
  def system_scheme(scheme)
    page.driver.browser.page.command("Emulation.setEmulatedMedia",
      features: [{name: "prefers-color-scheme", value: scheme}])
    page.evaluate_async_script(<<~JS)
      const done = arguments[0];
      requestAnimationFrame(() => requestAnimationFrame(done));
    JS
  end

  it "keeps explicit choices when the OS changes, while Auto follows the OS" do
    visit "/admin/failed_to_load"
    system_scheme("light")

    click_button "Auto", exact: true
    click_button "Light", exact: true
    system_scheme("dark")

    expect(page).to have_css("html.scheme-light:not(.dark)")
    expect(page).to have_css('meta[name="color-scheme"][content="light"]', visible: :all)

    click_button "Dark", exact: true
    system_scheme("light")

    expect(page).to have_css("html.scheme-dark.dark")
    expect(page).to have_css('meta[name="color-scheme"][content="dark"]', visible: :all)

    click_button "Auto", exact: true
    system_scheme("dark")

    expect(page).to have_css("html.scheme-auto.dark")
    expect(page).to have_css('meta[name="color-scheme"][content="light dark"]', visible: :all)

    system_scheme("light")
    expect(page).to have_css("html.scheme-auto:not(.dark)")
  end
end
