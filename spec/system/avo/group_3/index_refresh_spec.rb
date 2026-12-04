require "rails_helper"

# avo-hq/avo#3232
RSpec.describe "Index auto-refresh", type: :system do
  around do |example|
    original_project_refresh = Avo::Resources::Project.index_refresh_every
    original_review_refresh = Avo::Resources::Review.index_refresh_every
    Avo::Resources::Project.index_refresh_every = 1.second

    example.run
  ensure
    Avo::Resources::Project.index_refresh_every = original_project_refresh
    Avo::Resources::Review.index_refresh_every = original_review_refresh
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
    allow_any_instance_of(Avo::ResourcesController).to receive(:index).and_wrap_original do |original, *args|
      if original.receiver.request.headers["X-Index-Refresh"]
        reload_sent << true
        sleep 1.5
      end

      original.call(*args)
    end
    create :project, name: "First project"

    visit "/admin/resources/projects"
    Timeout.timeout(5) { reload_sent.pop }
    create :project, name: "Waiting project"
    row_checkbox(0).click

    # Long enough for the held reload to answer.
    sleep 2
    expect(row_checkbox(0)).to be_checked
    expect(page).not_to have_text("Waiting project")
  end

  it "waits while a menu in the list is open" do
    create :project, name: "First project"

    visit "/admin/resources/projects"
    find(".pagination__per-page-input").click
    expect(page).to have_css("#projects_body_content :popover-open")
    create :project, name: "Waiting project"

    sleep 2.5
    expect(page).to have_css("#projects_body_content :popover-open")
    expect(page).not_to have_text("Waiting project")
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

  it "refreshes the records of an association panel" do
    Avo::Resources::Review.index_refresh_every = 1.second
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
