require "rails_helper"

# The cascade and the picker, proven in a browser: a picked theme changes the
# resolved tokens and forces its scheme, the pickers it owns disappear and
# come back without a reload (with the user's own picks restored), the tiles
# preview their own theme's tokens, and the pick persists across a reload
# through the avo.theme cookie.
RSpec.describe "Themes", type: :system do
  let!(:user) { create :user, roles: {admin: true} }

  before do
    login_as user
    visit avo.resources_users_path
  end

  def token(name, selector: "body")
    page.evaluate_script("getComputedStyle(document.querySelector(#{selector.to_json})).getPropertyValue(#{name.to_json}).trim()")
  end

  def open_theme_panel
    find(".color-scheme-switcher--compact .color-scheme-switcher__compact-trigger", visible: :all).click
    expect(page).to have_css("#appearance_themes_compact[complete]")
  end

  def picker(target)
    "[data-appearance-target=\"#{target}\"]"
  end

  it "changes heading and body fonts per theme and restores the default" do
    page.driver.browser.resize(width: 900, height: 900)
    visit avo.resources_users_path
    open_theme_panel

    {
      redaction: ["Redaction 50", "Archivo", "Archivo"],
      playfair_display: ["Playfair Display", "Schibsted Grotesk", "Playfair Display"],
      paper: ["Inter", "Inter", "Inter"]
    }.each do |id, (font, body_font, description_font)|
      find("[data-appearance-theme='#{id}']").click
      expect(page).to have_css("html.avo-theme-#{id}")
      expect(token("font-family", selector: ".header__title")).to include(font)
      expect(token("font-family")).to include(body_font)
      expect(token("font-family", selector: ".header__description")).to include(description_font)
      expect(page.evaluate_async_script("document.fonts.load(#{"500 20px '#{font}'".to_json}).then(fonts => arguments[0](fonts.length > 0))")).to be(true)
    end
  end

  it "recolors a drawn chart from the theme's --chart-color-* variables" do
    create :project, status: "closed"
    visit avo.distribution_chart_full_path(resource_name: "projects", field_id: "status")
    expect(page).to have_css("#chart-full-status canvas")
    first_slice = "Chartkick.charts['chart-full-status'].getChartObject().data.datasets[0].backgroundColor[0]"

    expect(page.evaluate_script(first_slice)).to eq Avo.configuration.appearance.chart_colors.first
    page.execute_script("document.documentElement.classList.add('avo-theme-midnight')")
    expect(page.evaluate_script(first_slice)).to eq token("--chart-color-1", selector: "html").downcase
  end

  it "recolors each line chart series, stroke included, from the theme's --chart-color-* variables" do
    page.execute_script(<<~JS)
      const el = Object.assign(document.createElement("div"), {id: "line-chart", style: "height: 200px"})
      document.body.append(el)
      new Chartkick.LineChart("line-chart", [{name: "a", data: [[1, 1], [2, 2]]}, {name: "b", data: [[1, 2], [2, 1]]}], {colors: ["#111111", "#222222"]})
    JS
    strokes = "Chartkick.charts['line-chart'].getChartObject().data.datasets.map((dataset) => dataset.borderColor)"

    expect(page.evaluate_script(strokes)).to eq ["#111111", "#222222"]
    page.execute_script("document.documentElement.classList.add('avo-theme-midnight')")
    expect(page.evaluate_script(strokes)).to eq [token("--chart-color-1", selector: "html").downcase, token("--chart-color-2", selector: "html").downcase]
  end

  it "keeps an area chart's translucent fill when the theme color is not a six-digit hex" do
    page.execute_script(<<~JS)
      document.documentElement.style.setProperty("--chart-color-1", "rgb(10, 200, 30)")
      document.documentElement.style.setProperty("--chart-color-2", "oklch(70% 0.1 200)")
      document.documentElement.style.setProperty("--chart-color-3", "rgba(10, 200, 30, 0.2)")
      document.documentElement.style.setProperty("--chart-color-4", "not-a-color")
      const el = Object.assign(document.createElement("div"), {id: "area-chart", style: "height: 200px"})
      document.body.append(el)
      const series = ["a", "b", "c", "d"].map((name) => ({name, data: [[1, 1], [2, 2]]}))
      new Chartkick.AreaChart("area-chart", series, {colors: ["#111111", "#222222", "#333333", "#444444"]})
    JS
    fills = "Chartkick.charts['area-chart'].getChartObject().data.datasets.map((dataset) => dataset.backgroundColor)"

    expect(page.evaluate_script(fills)).to eq ["#0ac81e80", "oklch(0.7 0.1 200 / 0.5)", "rgba(10, 200, 30, 0.2)", "rgba(68, 68, 68, 0.5)"]
  end

  it "applies a theme, forces its scheme, and remembers the pick" do
    paper_accent = token("--color-accent")
    page.execute_script("document.documentElement.classList.add('neutral-theme-slate')")
    slate_neutral = token("--color-avo-neutral-500")
    page.execute_script("document.documentElement.classList.remove('neutral-theme-slate')")

    # The class alone changes the resolved tokens; a neutral pick in @layer
    # components still beats it, which is what lets Paper-style themes leave
    # the pickers open.
    page.execute_script("document.documentElement.classList.add('avo-theme-dracula')")
    expect(token("--color-accent")).not_to eq(paper_accent)
    dracula_accent = token("--color-accent")
    page.execute_script("document.documentElement.classList.add('neutral-theme-slate')")
    expect(token("--color-avo-neutral-500")).to eq(slate_neutral)
    expect(token("--color-accent")).to eq(dracula_accent)
    page.execute_script("document.documentElement.classList.remove('avo-theme-dracula', 'neutral-theme-slate')")

    # Pick through the UI: Dracula is dark, so <html> goes dark with it.
    page.driver.browser.resize(width: 900, height: 900) # compact switcher
    visit avo.resources_users_path
    expect(page).to have_no_css("html.dark")
    open_theme_panel
    find('[data-appearance-theme="dracula"]').click
    expect(page).to have_css("html.avo-theme-dracula.dark.scheme-dark")

    # Reload: the cookie carries it, server-side this time.
    visit avo.resources_users_path
    expect(page).to have_css("html.avo-theme-dracula.dark")
    expect(token("--color-accent")).to eq(dracula_accent)
  end

  it "keeps the theme the page loaded with when the user tries another and comes back" do
    allow(Avo.configuration.appearance).to receive_messages(persistence: :cookie, database_persistence?: false)
    page.driver.browser.resize(width: 900, height: 900)
    visit avo.resources_users_path
    open_theme_panel
    find('[data-appearance-theme="nord"]').click
    expect(page).to have_css("html.avo-theme-nord")

    visit avo.resources_users_path
    open_theme_panel
    find('[data-appearance-theme="dracula"]').click
    expect(page).to have_css("html.avo-theme-dracula")
    find('[data-appearance-theme="nord"]').click
    expect(page).to have_css("html.avo-theme-nord")

    visit avo.resources_users_path
    expect(page).to have_css("html.avo-theme-nord")
  end

  it "hides the pickers a theme owns without a reload and restores the user's picks on the way back" do
    page.driver.browser.resize(width: 900, height: 900)
    visit avo.resources_users_path
    open_theme_panel

    # On Paper, pick a neutral: the class lands on <html>.
    find('[data-theme="slate"]').click
    expect(page).to have_css("html.neutral-theme-slate")
    expect(page).to have_css(picker("neutralPicker"))
    expect(page).to have_css(picker("schemePicker"))

    # Dracula owns its palette: the sections hide and the neutral pick is lifted.
    find('[data-appearance-theme="dracula"]').click
    expect(page).to have_css("html.avo-theme-dracula")
    expect(page).to have_no_css("html.neutral-theme-slate")
    expect(page).to have_no_css(picker("neutralPicker"))
    expect(page).to have_no_css(picker("accentPicker"))
    expect(page).to have_no_css(picker("schemePicker"))
    expect(page).to have_css(picker("neutralPicker"), visible: :hidden)

    # Back to Paper: the sections return and so does the slate pick.
    find('[data-appearance-theme="paper"]').click
    expect(page).to have_css("html.avo-theme-paper.neutral-theme-slate")
    expect(page).to have_no_css("html.dark")
    expect(page).to have_css(picker("neutralPicker"))
    expect(page).to have_css(picker("accentPicker"))
    expect(page).to have_css(picker("schemePicker"))

    # A reload agrees with the browser: Paper with slate, cookies intact.
    visit avo.resources_users_path
    expect(page).to have_css("html.avo-theme-paper.neutral-theme-slate")
  end

  it "keeps the compact panel in step with a theme picked in the desktop pill" do
    # The pick is not saved, so the compact tiles, loaded after it, can only learn it from the page.
    allow(Avo.configuration.appearance).to receive(:save_settings_block).and_return(-> {})
    page.driver.browser.resize(width: 1400, height: 900)
    visit avo.resources_users_path
    find(".color-scheme-switcher--inline .color-scheme-switcher__button--theme", match: :first).click
    find(".color-scheme-switcher--inline [data-appearance-theme='dracula']").click

    expect(page).to have_css("html.avo-theme-dracula")
    page.driver.browser.resize(width: 900, height: 900)
    open_theme_panel
    expect(page).to have_css(".color-scheme-switcher--compact .color-scheme-switcher__theme-option--active[data-appearance-theme='dracula']")
  end

  it "lists themes in three groups: both schemes, light, dark" do
    page.driver.browser.resize(width: 900, height: 900)
    visit avo.resources_users_path
    open_theme_panel
    # The tiles arrive after the panel opened, and the keyboard still starts on the active one.
    expect(page).to have_css("[data-appearance-theme='paper']:focus")

    groups = all(".color-scheme-switcher__theme-group")
    expect(groups.map { |g| g.find(".color-scheme-switcher__theme-group-label").text }).to eq(["LIGHT & DARK", "LIGHT", "DARK"])
    expect(groups[0]).to have_css('[data-appearance-theme="paper"]')
    expect(groups[1]).to have_css('[data-appearance-theme="coastal"]')
    expect(groups[1]).to have_no_css('[data-appearance-theme="nord"]')
    expect(groups[2]).to have_css('[data-appearance-theme="nord"]')
  end

  it "turns transitions off while previewing and back on afterwards" do
    page.driver.browser.resize(width: 900, height: 900)
    visit avo.resources_users_path
    open_theme_panel
    # System tests run with reduced motion, which already snaps the checkbox,
    # so probe with an element that transitions regardless.
    page.execute_script(%(document.body.insertAdjacentHTML("beforeend", '<div id="probe" style="transition: opacity 1s"></div>')))
    expect(token("transition-property", selector: "#probe")).to eq("opacity")

    find('[data-appearance-theme="nord"]').hover
    expect(page).to have_css("html.theme-previewing")
    expect(token("transition-property", selector: "#probe")).to eq("none")

    find(".color-scheme-switcher__section-label", match: :first).hover
    expect(page).to have_no_css("html.theme-previewing")
    expect(token("transition-property", selector: "#probe")).to eq("opacity")
  end

  it "previews a theme on hover, scheme included, and reverts on leave" do
    page.driver.browser.resize(width: 900, height: 900)
    visit avo.resources_users_path
    open_theme_panel
    find('[data-appearance-theme="nord"]').hover
    expect(page).to have_css("html.avo-theme-nord.dark")
    find(".color-scheme-switcher__section-label", match: :first).hover
    expect(page).to have_no_css("html.avo-theme-nord")
    expect(page).to have_css("html.avo-theme-paper")
    expect(page).to have_no_css("html.dark")
  end

  it "draws each tile in its own theme's tokens, whatever scheme the page is in" do
    page.driver.browser.resize(width: 900, height: 900)
    visit avo.resources_users_path
    open_theme_panel

    nord = token("--color-navbar-background", selector: ".theme-tile.avo-theme-nord")
    solarized = token("--color-navbar-background", selector: ".theme-tile.avo-theme-solarized_light")
    paper = token("--color-navbar-background", selector: ".theme-tile.avo-theme-paper")

    expect(nord).not_to eq(paper)
    expect(solarized).not_to eq(nord)
    # Sidebar derives from background: re-derived on the tile, not inherited from <html>.
    expect(token("--color-sidebar-background", selector: ".theme-tile.avo-theme-solarized_light")).not_to eq(token("--color-sidebar-background", selector: ".theme-tile.avo-theme-paper"))
    # A dark theme's tile stays dark on this light page.
    expect(token("--color-background", selector: ".theme-tile.avo-theme-nord")).to eq(token("--color-avo-neutral-900", selector: ".theme-tile.avo-theme-nord"))
  end

  it "reloads when switching to a theme with partial overrides and shows its partial" do
    page.driver.browser.resize(width: 900, height: 900)
    visit avo.resources_users_path
    expect(page).to have_no_css('[data-theme-partial="lagoon"]')

    open_theme_panel
    find('[data-appearance-theme="lagoon"]').click

    expect(page).to have_css('[data-theme-partial="lagoon"]')
    expect(page).to have_css("html.avo-theme-lagoon")
    expect(token("background-image", selector: ".main-content")).to include("linear-gradient")
    expect(token("font-family")).to eq("Figtree, ui-sans-serif, system-ui, sans-serif")

    visit avo.edit_resources_user_path(user)
    expect(token("font-size", selector: "input.input--size-md")).to eq("16px")
  end
end
