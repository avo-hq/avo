# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Tags field on the index", type: :request do
  let(:admin_user) { create :user, roles: {admin: true} }

  before do
    login_as admin_user, scope: :user
  end

  def tag_queries_for(path)
    queries = []
    callback = ->(*, payload) { queries << payload[:sql] if payload[:sql].include?('FROM "tags"') }
    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { get path }
    expect(response).to have_http_status :ok
    queries
  end

  it "loads the tags of a table page in one query, whatever the number of rows" do
    event = create :event
    3.times { |index| create :volunteer, event:, interest_list: ["interest-#{index}"] }

    one_row = tag_queries_for "/admin/resources/volunteers?view_type=table&per_page=1"
    three_rows = tag_queries_for "/admin/resources/volunteers?view_type=table&per_page=3"

    expect(three_rows.size).to eq one_row.size
    expect(response.body).to include("interest-0", "interest-1", "interest-2")
  end

  # Preloaded, each row's tags would follow the page's first use of each tag instead of the row's own taggings.
  it "keeps each row's order of ordered tags on the table" do
    create(:post, user: admin_user).update!(tag_list: ["apple", "mango"])
    create(:post, user: admin_user).update!(tag_list: ["mango", "apple"])

    get "/admin/resources/posts?view_type=table&sort_by=id&sort_direction=asc"

    expect(response.body.scan(/apple|mango/)).to eq %w[apple mango mango apple]
  end
end
