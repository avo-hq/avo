require "rails_helper"

RSpec.describe "Reload button", type: :system do
  describe "reload button" do
    let!(:user) { create :user, id: 39 }
    let!(:team) { create :team, id: 4 }
    let!(:review) { create :review, reviewable: team, user: user, body: "Initial review body" }
    context "Teams" do
      it "press the reload button and it will refresh the Turbo-Frame", js: true do
        visit "/admin/resources/teams/4"
        scroll_to has_many_field_show_reviews_frame = find('turbo-frame[id="has_many_field_show_reviews"]')

        expect(page).to have_content("Initial review body")

        review.update(body: "Updated review body")

        expect(page).to have_content("Initial review body")

        within(has_many_field_show_reviews_frame) do
          find("[data-controller='panel-refresh']").click
        end

        expect(page).to have_content("Updated review body")
      end

      it "stops showing that it loads when the request fails" do
        visit "/admin/resources/teams/4"
        frame = find('turbo-frame[id="has_many_field_show_reviews"]')
        scroll_to frame
        expect(page).to have_content("Initial review body")

        page.driver.url_blocklist = [/has_many_field_show_reviews/]
        frame.find("[data-controller='panel-refresh']").click
        sleep 0.5

        expect(page).to have_no_css("turbo-frame.opacity-50")
        expect(page).to have_no_css("[data-controller='panel-refresh'] .animate-spin")
      end
    end
  end
end
