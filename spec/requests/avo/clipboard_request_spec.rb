require "rails_helper"

RSpec.describe "Copyable fields", type: :request do
  it "sends the copied-state icon once per page, not once per copy button" do
    login_as create(:user, roles: {admin: true})
    create_list :user, 3

    get "/admin/resources/users"

    expect(Nokogiri::HTML(response.body).css("[data-controller='clipboard']").size).to eq 4
    expect(response.body.scan("M9 14l2 2l4 -4").size).to eq 1
  end

  it "names every copy button" do
    login_as create(:user, roles: {admin: true})

    get "/admin/resources/users"

    names = Nokogiri::HTML(response.body).css("[data-clipboard-target='button']").map { |button| button["aria-label"] }
    expect(names).to eq [I18n.t("avo.copy")]
  end
end
