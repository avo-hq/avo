require "rails_helper"

RSpec.describe "Discreet information", type: :request do
  it "shows the record's to_param as its ID, so an app that hides its primary keys keeps them hidden" do
    user = create :user, roles: {admin: true}
    login_as user

    get "/admin/resources/users/#{user.to_param}"

    id_item = Nokogiri::HTML(response.body).css(".discreet-information__key-value").find { |item| item.text.include?("ID") }
    expect(id_item.at_css(".discreet-information__value").text.strip).to eq user.slug
  end
end
