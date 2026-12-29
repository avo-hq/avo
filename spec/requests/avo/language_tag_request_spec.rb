require "rails_helper"

RSpec.describe "Language tag", type: :request do
  before { login_as create(:user, roles: {admin: true}) }

  it "marks a Ukrainian page with the language tag for Ukrainian" do
    get "/admin/media-library?force_locale=ua"
    page = Nokogiri::HTML5(response.body, max_errors: 100)

    expect(page.at_css("html")["lang"]).to eq "uk"
    expect(page.css(".locale-selector__form [lang='ua']")).to be_empty
  end
end
