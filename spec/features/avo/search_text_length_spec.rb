# frozen_string_literal: true

require "rails_helper"

RSpec.feature "Search text length", type: :feature do
  it "searches with the first 200 characters of the text" do
    create :project, name: "q" * 200

    visit avo.resources_projects_path(q: "#{"q" * 200}zzz")

    expect(page).to have_content("q" * 200)
  end
end
