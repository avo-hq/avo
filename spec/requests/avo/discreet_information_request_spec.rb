require "rails_helper"

RSpec.describe "Discreet information", type: :request do
  it "shows the record's to_param as its ID, so an app that hides its primary keys keeps them hidden" do
    user = create :user, roles: {admin: true}
    login_as user

    get "/admin/resources/users/#{user.to_param}"

    id_item = Nokogiri::HTML(response.body).css(".discreet-information__key-value").find { |item| item.text.include?("ID") }
    expect(id_item.at_css(".discreet-information__value").text.strip).to eq user.slug
  end

  it "links only to a path or to an http, https, mailto or tel url" do
    login_as create(:user, roles: {admin: true})
    project = create :project, name: "javascript:alert(1)"
    declared = [Avo::Resources::Project.discreet_information, Avo::Resources::Project.external_link]
    Avo::Resources::Project.external_link = -> { record.name }
    Avo::Resources::Project.discreet_information = [
      {as: :text, text: "From the record", url: -> { record.name }},
      {as: :text, text: "Not UTF-8", url: -> { "\xFFjavascript:alert(1)" }},
      {as: :text, text: "Site", url: "https://example.com/projects"}
    ]

    get "/admin/resources/projects/#{project.to_param}"

    page = Nokogiri::HTML(response.body)
    expect(page.css(".discreet-information").map { |item| [item.text.strip, item.name, item["href"]] }).to eq([
      ["From the record", "div", nil],
      ["Not UTF-8", "div", nil],
      ["Site", "a", "https://example.com/projects"]
    ])
    expect(page.css("a").map { |link| link["href"] }).not_to include("javascript:alert(1)")
  ensure
    Avo::Resources::Project.discreet_information, Avo::Resources::Project.external_link = declared
  end

  it "shows the plain time in a locale without relative times" do
    login_as create(:user, roles: {admin: true})
    project = create :project, created_at: Time.utc(2026, 5, 22, 10, 13, 34)
    declared = Avo::Resources::Project.discreet_information
    Avo::Resources::Project.discreet_information = :created_at

    get "/admin/resources/projects/#{project.to_param}", params: {force_locale: "de"}

    value = Nokogiri::HTML(response.body).at_css(".discreet-information__value").text.strip
    expect(value).to eq project.created_at.strftime("%Y-%m-%d %H:%M:%S")
  ensure
    Avo::Resources::Project.discreet_information = declared
  end
end
