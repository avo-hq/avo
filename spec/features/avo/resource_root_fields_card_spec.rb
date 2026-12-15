require "rails_helper"

RSpec.feature "Root fields next to a declared panel", type: :feature do
  let!(:course) { create :course }

  before do
    Avo::Resources::Course.with_temporary_items do
      field :name, as: :text
      panel title: "Where" do
        field :country, as: :text
      end
    end
  end

  after { Avo::Resources::Course.restore_items_from_backup }

  it "renders them inside a card on show and edit" do
    visit "/admin/resources/courses/#{course.to_param}"
    expect(page).to have_css ".card [data-field-id='name']"

    visit "/admin/resources/courses/#{course.to_param}/edit"
    expect(page).to have_css ".card [data-field-id='name']"
  end
end
