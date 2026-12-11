require "rails_helper"

RSpec.describe "Discreet information", type: :request do
  it "links only to a path or to an http, https, mailto or tel url" do
    login_as create(:user, roles: {admin: true})
    project = create :project, name: "javascript:alert(1)"
    declared = [Avo::Resources::Project.discreet_information, Avo::Resources::Project.external_link]
    Avo::Resources::Project.external_link = -> { record.name }
    Avo::Resources::Project.discreet_information = [
      {label: "From the record", url: -> { record.name }},
      {label: "Not UTF-8", url: -> { "\xFFjavascript:alert(1)" }},
      {label: "Site", url: "https://example.com/projects"}
    ]

    get "/admin/resources/projects/#{project.to_param}"

    page = Nokogiri::HTML(response.body)
    links = page.css("a").map { |link| link["href"] }
    expect(links).to include("https://example.com/projects")
    expect(links).not_to include("javascript:alert(1)")
    expect(page.text).to include("From the record", "Not UTF-8")
  ensure
    Avo::Resources::Project.discreet_information, Avo::Resources::Project.external_link = declared
  end
end
