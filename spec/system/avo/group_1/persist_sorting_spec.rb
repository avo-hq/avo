require "rails_helper"

# With `config.persistence` on, the sort a user picks from a table header comes back on every visit, until
# they reset it. The reset link carries no sort params, so it needs its own signal not to look like a visit.
RSpec.describe "Persist sorting", type: :system do
  let!(:alpha) { create :project, name: "Alpha" }
  let!(:zed) { create :project, name: "Zed" }

  let(:url) { "/admin/resources/projects" }

  def first_row_name
    first("tr[data-record-id] td[data-field-id='name']").text
  end

  # A sort URL visited before shows Turbo's cached copy and its URL at once, while the request that stores the sort
  # is still out. Turbo keeps <html> aria-busy until the server's page is in.
  def sort_name_ascending
    find('svg[data-tippy-content="Sort descending"]', match: :first).click
    expect(page).to have_current_path(/sort_direction=desc/)
    expect(page).to have_css("html:not([aria-busy])")
    find('svg[data-tippy-content="Sort ascending"]', match: :first).click
    expect(page).to have_current_path(/sort_direction=asc/)
    expect(page).to have_css("html:not([aria-busy])")
  end

  context "with session persistence" do
    around do |example|
      Avo.configuration.persistence = {driver: :session}
      example.run
    ensure
      Avo.configuration.persistence = {driver: nil}
    end

    it "brings the picked sort back on a plain visit until it is reset" do
      visit url
      expect(first_row_name).to eq "Zed"

      sort_name_ascending
      expect(first_row_name).to eq "Alpha"

      visit url
      expect(first_row_name).to eq "Alpha"
      expect(page).to have_css 'svg[data-tippy-content="Reset sorting"]'

      find('svg[data-tippy-content="Reset sorting"]', match: :first).click
      expect(page).to have_current_path(/reset_sorting/)
      expect(first_row_name).to eq "Zed"

      visit url
      expect(first_row_name).to eq "Zed"
      expect(page).not_to have_css 'svg[data-tippy-content="Reset sorting"]'
    end

    # The reset flag stays in the address bar, and the sort links are built from it.
    it "remembers a sort picked right after a reset" do
      visit url
      sort_name_ascending
      find('svg[data-tippy-content="Reset sorting"]', match: :first).click
      expect(page).to have_current_path(/reset_sorting/)

      sort_name_ascending
      expect(page).not_to have_current_path(/reset_sorting/)

      visit url
      expect(first_row_name).to eq "Alpha"
    end
  end

  context "with session persistence but sorting turned off" do
    around do |example|
      Avo.configuration.persistence = {driver: :session, sorting: false}
      example.run
    ensure
      Avo.configuration.persistence = {driver: nil}
    end

    it "forgets the picked sort on a plain visit" do
      visit url
      sort_name_ascending
      expect(first_row_name).to eq "Alpha"

      visit url
      expect(first_row_name).to eq "Zed"
    end
  end
end
