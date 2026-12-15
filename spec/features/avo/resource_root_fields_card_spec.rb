require "rails_helper"

RSpec.feature "Root fields next to a declared panel", type: :feature do
  let!(:course) { create :course }

  before do
    Avo::Resources::Course.with_temporary_items do
      tool Avo::ResourceTools::SidebarTool
      field :name, as: :text
      panel title: "Where" do
        field :country, as: :text
      end
    end
  end

  after { Avo::Resources::Course.restore_items_from_backup }

  it "renders them inside a card on show and edit, and leaves a tool above them out of the card" do
    visit "/admin/resources/courses/#{course.to_param}"
    expect(page).to have_css ".card [data-field-id='name']"
    expect(page).to have_css "h3", text: "sidebar partial is waiting"
    expect(page).to have_no_css ".card h3", text: "sidebar partial is waiting"

    visit "/admin/resources/courses/#{course.to_param}/edit"
    expect(page).to have_css ".card [data-field-id='name']"
  end
end
