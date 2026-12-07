require "rails_helper"

# avo-hq/avo#3232
RSpec.describe "Index auto-refresh", type: :request do
  let(:admin_user) { create :user, roles: {admin: true} }

  before do
    login_as admin_user
  end

  def listing(id = "projects_body_content")
    Nokogiri::HTML(response.body).at_css("##{id}")
  end

  def refresh_projects_every(value)
    allow(Avo::Resources::Project).to receive(:index_refresh_every).and_return(value)
  end

  it "doesn't refresh the records by default" do
    create :project

    get "/admin/resources/projects"

    expect(listing).to be_present
    expect(response.body).not_to include("resource-refresh")
  end

  it "refreshes the records from the page's URL, with its sorting and page" do
    refresh_projects_every 30.seconds
    create :project

    get "/admin/resources/projects?sort_by=name&sort_direction=asc&page=1"

    expect(listing["data-controller"]).to eq("resource-refresh")
    expect(listing["data-resource-refresh-interval-value"]).to eq("30000")
    expect(listing["data-resource-refresh-url-value"]).to eq("/admin/resources/projects?sort_by=name&sort_direction=asc&page=1")
  end

  it "doesn't refresh the records with 0" do
    refresh_projects_every 0

    get "/admin/resources/projects"

    expect(listing["data-controller"]).to be_nil
  end

  # A browser fires a longer timer at once, so the list would reload in a loop.
  it "caps the interval at the longest timer a browser holds" do
    refresh_projects_every 30.days

    get "/admin/resources/projects"

    expect(listing["data-resource-refresh-interval-value"]).to eq((2**31 - 1).to_s)
  end

  describe "the filters bar" do
    let(:reload_headers) { {"Accept" => "text/vnd.turbo-stream.html", "X-Search-Request" => "resource-search-controller", "X-Index-Refresh" => "true"} }

    def stream_actions
      Nokogiri::HTML(response.body).css("turbo-stream").map { |stream| stream["action"] }
    end

    it "shows once a reload brings the Index its first records" do
      refresh_projects_every 10.seconds
      create :project

      get "/admin/resources/projects", headers: reload_headers

      expect(stream_actions).to eq(["replace", "remove_css_class"])
    end

    it "stays as the page drew it when a panel's reload empties the panel" do
      allow(Avo::Resources::Review).to receive(:index_refresh_every).and_return(10.seconds)
      team = create :team
      course = create :course

      get "/admin/resources/teams/#{team.to_param}/reviews?turbo_frame=has_many_field_show_reviews", headers: reload_headers
      expect(stream_actions).to eq(["replace"])

      get "/admin/resources/courses/#{course.to_param}/attendees?turbo_frame=has_many_field_show_attendees&view=show", headers: reload_headers
      expect(stream_actions).to eq(["replace"])
    end
  end

  it "doesn't refresh a map" do
    allow(Avo::Resources::City).to receive(:index_refresh_every).and_return(10.seconds)

    get "/admin/resources/cities?view_type=map"

    expect(listing("cities_body_content")["data-controller"]).to be_nil
  end

  it "passes an association panel's parent to the block" do
    team = create :team
    create :review, reviewable: team
    allow(Avo::Resources::Review).to receive(:index_refresh_every)
      .and_return(-> { 20.seconds if parent_record.present? && parent_resource.is_a?(Avo::Resources::Team) })

    get "/admin/resources/teams/#{team.to_param}/reviews?turbo_frame=has_many_field_show_reviews"
    expect(listing("reviews_body_content")["data-resource-refresh-interval-value"]).to eq("20000")

    get "/admin/resources/reviews"
    expect(listing("reviews_body_content")["data-controller"]).to be_nil
  end
end
