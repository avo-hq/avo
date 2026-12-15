require "rails_helper"

# avo-hq/avo#3232
RSpec.describe "Index auto-refresh", type: :system do
  before do
    allow(Avo::Resources::Project).to receive(:index_refresh_every).and_return(1.second)
  end

  let(:search_input) { find('[data-resource-search-target="input"]') }

  # A reload replaces the list, so the mark is gone once one has landed.
  def wait_for_a_reload
    page.execute_script("document.getElementById('projects_body_content').dataset.beforeReload = 'true'")
    expect(page).to have_css("#projects_body_content:not([data-before-reload])", wait: 5)
  end

  it "shows the records created after the page loaded" do
    create :project, name: "First project"

    visit "/admin/resources/projects"
    expect(page).to have_text("First project")

    create :project, name: "Fresh project"

    expect(page).to have_text("Fresh project")
    expect(page).to have_current_path("/admin/resources/projects")
  end

  it "keeps the search the user typed, with the search box still focused" do
    create :project, name: "Alpha release"
    create :project, name: "Unrelated project"

    visit "/admin/resources/projects"
    write_in_search("release")
    expect(page).not_to have_text("Unrelated project")

    create :project, name: "Beta release"
    create :project, name: "Another unrelated project"

    expect(page).to have_text("Beta release")
    expect(page).to have_text("Alpha release")
    expect(page).not_to have_text("Unrelated project")
    expect(page).not_to have_text("Another unrelated project")
    expect(search_input.value).to eq("release")
  end

  it "waits while records are selected" do
    create :project, name: "First project"

    visit "/admin/resources/projects"
    row_checkbox(0).click
    create :project, name: "Waiting project"

    # Long enough for two reloads.
    sleep 2.5
    expect(page).not_to have_text("Waiting project")
    expect(row_checkbox(0)).to be_checked

    row_checkbox(0).click

    expect(page).to have_text("Waiting project")
  end

  it "keeps a row selected while a reload is on its way" do
    reload_sent = Queue.new
    release_reload = Queue.new
    allow_any_instance_of(Avo::ResourcesController).to receive(:index).and_wrap_original do |original, *args|
      if original.receiver.request.headers["X-Index-Refresh"]
        reload_sent << true
        release_reload.pop(timeout: 5)
      end

      original.call(*args)
    end
    create :project, name: "First project"

    visit "/admin/resources/projects"
    expect(reload_sent.pop(timeout: 5)).to be(true)
    create :project, name: "Waiting project"
    row_checkbox(0).click
    release_reload << true
    page.driver.browser.network.wait_idle

    # Turbo renders a stream on the next frame.
    sleep 0.3
    expect(row_checkbox(0)).to be_checked
    expect(page).not_to have_text("Waiting project")
  end

  # avo-dynamic_filters applies a filter with a morph, which keeps the list's element and changes its URL.
  it "drops a reload that was on its way when a morph moved the list to another search" do
    reload_sent = Queue.new
    release_reload = Queue.new
    held = false
    allow_any_instance_of(Avo::ResourcesController).to receive(:index).and_wrap_original do |original, *args|
      if original.receiver.request.headers["X-Index-Refresh"] && !held
        held = true
        reload_sent << true
        release_reload.pop(timeout: 5)
      end

      original.call(*args)
    end
    create :project, name: "Alpha release"
    create :project, name: "Unrelated project"

    visit "/admin/resources/projects"
    expect(reload_sent.pop(timeout: 5)).to be(true)
    page.execute_script(<<~JS)
      Turbo.visit("/admin/resources/projects?q=release", {action: "replace", refresh: {method: "morph", scroll: "preserve"}})
    JS
    expect(page).not_to have_text("Unrelated project")
    release_reload << true
    page.driver.browser.network.wait_idle

    # Turbo renders a stream on the next frame.
    sleep 0.3
    expect(page).not_to have_text("Unrelated project")
  end

  it "keeps a control in the list focused for a keyboard user" do
    create :project, name: "First project"

    visit "/admin/resources/projects"
    row_checkbox(0).send_keys(:tab, [:shift, :tab])
    wait_for_a_reload

    expect(page.evaluate_script("document.activeElement === document.querySelectorAll('#projects_body_content [data-item-select-all-target=itemCheckbox]')[0]")).to be(true)
  end

  it "waits while a menu in the list is open, and refreshes once it's closed with Escape" do
    create :project, name: "First project"

    visit "/admin/resources/projects"
    find(".pagination__per-page-input").click
    expect(page).to have_css("#projects_body_content :popover-open")
    create :project, name: "Waiting project"

    sleep 2.5
    expect(page).to have_css("#projects_body_content :popover-open")
    expect(page).not_to have_text("Waiting project")

    find(".pagination__per-page-input").send_keys(:escape)

    expect(page).to have_text("Waiting project")
  end

  it "waits while the user moves through the rows with the arrow keys" do
    create :project, name: "First project"

    visit "/admin/resources/projects"
    table = find('[data-index-row-navigator-target="table"]')
    table.send_keys(:down)
    expect(page).to have_css("tr.is-keyboard-focused")
    create :project, name: "Waiting project"

    sleep 2.5
    expect(page).not_to have_text("Waiting project")

    table.send_keys(:escape)

    expect(page).to have_text("Waiting project")
  end

  it "waits while the user has text in the list selected" do
    create :project, name: "First project"

    visit "/admin/resources/projects"
    page.execute_script(<<~JS)
      const cell = [...document.querySelectorAll("#projects_body_content td")].find((td) => td.textContent.includes("First project"))
      getSelection().selectAllChildren(cell)
    JS
    create :project, name: "Waiting project"

    sleep 2.5
    expect(page).not_to have_text("Waiting project")

    page.execute_script("getSelection().removeAllRanges()")

    expect(page).to have_text("Waiting project")
  end

  # avo-record_reordering marks the list busy while a row is dragged and its new position saved.
  it "waits while something in the list is marked busy" do
    create :project, name: "First project"

    visit "/admin/resources/projects"
    page.execute_script("document.querySelector('#projects_body_content tbody').setAttribute('aria-busy', 'true')")
    create :project, name: "Waiting project"

    sleep 2.5
    expect(page).not_to have_text("Waiting project")

    page.execute_script("document.querySelector('#projects_body_content tbody').removeAttribute('aria-busy')")

    expect(page).to have_text("Waiting project")
  end

  it "doesn't leave a hovered tooltip on screen" do
    create :project, name: "First project"

    visit "/admin/resources/projects"
    row_checkbox(0).hover
    expect(page).to have_css(".tippy-box", text: "Select item")

    wait_for_a_reload
    search_input.hover

    expect(page).not_to have_css(".tippy-box")
  end

  it "keeps a hovered tooltip outside the list open" do
    create :project, name: "First project"

    visit "/admin/resources/projects"
    find("[data-button='resource-filters']").hover
    expect(page).to have_css(".tippy-box", text: "Click to reveal filters")

    wait_for_a_reload

    expect(page).to have_css(".tippy-box", text: "Click to reveal filters")
  end

  it "keeps a wide table scrolled sideways" do
    Capybara.current_session.current_window.resize_to(700, 900)
    create :project, name: "First project"

    visit "/admin/resources/projects"
    page.execute_script("document.querySelector('#projects_body_content .card__wrapper').scrollLeft = 300")
    wait_for_a_reload

    expect(page.evaluate_script("document.querySelector('#projects_body_content .card__wrapper').scrollLeft")).to eq(300)
  ensure
    Capybara.current_session.current_window.resize_to(1400, 1024)
  end

  it "doesn't send the user to a panel's reload when they sign in again" do
    allow(Avo::Resources::Review).to receive(:index_refresh_every).and_return(1.second)
    team = create :team

    visit "/admin/resources/teams/#{team.to_param}"
    scroll_to has_many_field_wrapper(id: :reviews)
    expect(page).to have_css("#reviews_body_content[data-controller='resource-refresh']")

    # Signs the user out of every session without leaving the page. Clearing the cookies races the reloads in flight.
    admin.update!(password: "a-new-password-123")
    page.driver.browser.network.clear_traffic
    Timeout.timeout(5) do
      sleep 0.1 until page.driver.browser.network.traffic.any? { |exchange| exchange.url&.include?("/reviews?") && exchange.finished? }
    end

    visit "/users/sign_in"
    fill_in "user_email", with: admin.email
    fill_in "user_password", with: "a-new-password-123"
    click_on "Log in"

    expect(page).to have_current_path("/admin/resources/projects")
  end

  it "refreshes the records of an association panel" do
    allow(Avo::Resources::Review).to receive(:index_refresh_every).and_return(1.second)
    team = create :team
    create :review, reviewable: team, body: "First review"

    visit "/admin/resources/teams/#{team.to_param}"
    reviews_frame = has_many_field_wrapper(id: :reviews)
    scroll_to reviews_frame
    within(reviews_frame) do
      expect(page).to have_text("First review")
    end

    create :review, reviewable: team, body: "Fresh review"
    create :review, body: "Another team's review"

    within(reviews_frame) do
      expect(page).to have_text("Fresh review")
      expect(page).not_to have_text("Another team's review")
    end
  end
end
