require "rails_helper"

RSpec.describe "Search", type: :system do
  let!(:course) { create :course, name: "Ruby on Rails" }
  let!(:other_course) { create :course, name: "Advanced Elixir" }

  describe "resource search with multi-word query" do
    it "finds the record when searching with multiple words" do
      visit "admin/resources/courses"

      write_in_search("Ruby on Rails")

      expect(page).to have_text("1 record")
      expect(page).to have_selector("[data-component-name='avo/index/table_row_component'][data-resource-id='#{course.to_param}']")
      expect(page).not_to have_selector("[data-component-name='avo/index/table_row_component'][data-resource-id='#{other_course.to_param}']")
    end

    it "finds the record when searching with a partial multi-word query" do
      visit "admin/resources/courses"

      write_in_search("Ruby on")

      expect(page).to have_text("1 record")
      expect(page).to have_selector("[data-component-name='avo/index/table_row_component'][data-resource-id='#{course.to_param}']")
      expect(page).not_to have_selector("[data-component-name='avo/index/table_row_component'][data-resource-id='#{other_course.to_param}']")
    end
  end

  it "doesn't leave a hovered tooltip of the list on screen when it replaces the list" do
    create :project, name: "First project"
    create :project, name: "Second project"

    visit "/admin/resources/projects"
    row_checkbox(0).hover
    expect(page).to have_css(".tippy-box", text: "Select item")

    write_in_search("First")
    expect(page).not_to have_text("Second project")
    find('[data-resource-search-target="input"]').hover

    expect(page).not_to have_css(".tippy-box")
  end
end
