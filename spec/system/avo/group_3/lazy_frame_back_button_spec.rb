require "rails_helper"

# avo-hq/avo#2607: a lazy frame restored from Turbo's cache ignored its next navigation (hotwired/turbo#886).
RSpec.describe "Lazy association panel after the Back button", type: :system do
  let!(:project) { create :project, users: create_list(:user, 9) }

  it "still paginates" do
    visit avo.resources_project_path(project)

    scroll_to has_and_belongs_to_many_field_wrapper(id: :users)
    within("turbo-frame#has_and_belongs_to_many_field_show_users[complete]") do
      find('a[aria-label="View user"]', match: :first).click
    end
    wait_for_loaded

    page.go_back
    wait_for_loaded

    scroll_to has_and_belongs_to_many_field_wrapper(id: :users)
    within("turbo-frame#has_and_belongs_to_many_field_show_users") do
      find('a[data-turbo-frame="has_and_belongs_to_many_field_show_users"]', text: "2").click
      expect(page).to have_css(".pagination__info-number", text: "9-9")
    end
  end
end
