require "rails_helper"

RSpec.describe "A record that does not exist", type: :request do
  before { login_as create(:user, roles: {admin: true}) }

  # Movies are an array resource and posts use `find_by_slug`; both finders answer nil.
  %w[/movies/999 /movies/999/edit /posts/no-such-slug /posts/no-such-slug/edit].each do |path|
    it "is not found at #{path}" do
      expect { get "/admin/resources#{path}" }.to raise_error(ActiveRecord::RecordNotFound)
    end
  end

  it "is not found through its parent" do
    user = create :user

    expect { get "/admin/resources/users/#{user.to_param}/posts/no-such-slug" }.to raise_error(ActiveRecord::RecordNotFound)
  end

  it "still shows the records that exist" do
    get "/admin/resources/movies/1"
    expect(response).to have_http_status(:ok)

    get "/admin/resources/posts/#{create(:post).to_param}"
    expect(response).to have_http_status(:ok)
  end
end
