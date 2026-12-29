require "rails_helper"

RSpec.describe "Table header", type: :request do
  before { login_as create(:user, roles: {admin: true}) }

  it "puts the table's header cells in a row" do
    create :post
    get "/admin/resources/posts?view_type=table"

    expect(response.body).to match(/<thead[^>]*>\s*<tr>/)
  end
end
