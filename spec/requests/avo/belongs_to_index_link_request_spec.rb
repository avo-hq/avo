require "rails_helper"

RSpec.describe "Belongs to index links", type: :request do
  let(:project) { create :project }
  let!(:comment) { create :comment, commentable: project, user: create(:user) }

  before { login_as create(:user, roles: {admin: true}) }

  def user_link
    URI.parse(Capybara.string(response.body).find('td[data-field-id="user"] a')[:href])
  end

  it "keeps the parent when the user field links to the comment in an association" do
    get "/admin/resources/projects/#{project.to_param}/comments", params: {turbo_frame: "has_many_field_show_comments"}

    link = user_link
    expect(link.path).to eq "/admin/resources/comments/#{comment.to_param}"
    expect(Rack::Utils.parse_query(link.query)).to eq(
      "via_resource_class" => "Avo::Resources::Project",
      "via_record_id" => project.to_param
    )
  end

  it "does not pass the parent to a link to the related user" do
    review = create :review, reviewable: project, user: comment.user
    get "/admin/resources/projects/#{project.to_param}/reviews", params: {turbo_frame: "has_many_field_show_reviews"}

    link = user_link
    expect(link.path).to eq "/admin/resources/users/#{review.user.to_param}"
    expect(link.query).to be_nil
  end

  it "keeps the return path without a parent on the comments index" do
    get "/admin/resources/comments"

    expect(Rack::Utils.parse_query(user_link.query)).to match("return_to" => be_present)
  end
end
