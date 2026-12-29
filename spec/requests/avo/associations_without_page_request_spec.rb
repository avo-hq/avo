require "rails_helper"

RSpec.describe "Association pages that a field does not have", type: :request do
  before { login_as create(:user, roles: {admin: true}) }

  let(:has_one_path) { "/admin/resources/posts/#{create(:post).to_param}/cover_attachment" }
  let(:array_path) { "/admin/resources/playgrounds/#{Playground.create!(name: "Demo").to_param}/array_values" }

  it "has no list for a has_one field" do
    expect { get has_one_path }.to raise_error(ActiveRecord::RecordNotFound)
  end

  it "has no attach form for an array field" do
    expect { get "#{array_path}/new" }.to raise_error(ActiveRecord::RecordNotFound)
  end

  it "still has the pages that the fields do have" do
    get "#{has_one_path}/new"
    expect(response).to have_http_status(:ok)

    get array_path
    expect(response).to have_http_status(:ok)
  end
end
