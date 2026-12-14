# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Index rows type checks", type: :request do
  let(:admin_user) { create :user, roles: {admin: true} }

  before do
    login_as admin_user, scope: :user
  end

  # A type check through `ancestors` copies the class's whole ancestor list, and the table view runs dozens per row.
  it "builds no more ancestor lists for more rows" do
    ancestor_lists = ->(posts) do
      Post.delete_all
      create_list :post, posts, user: admin_user
      calls = 0
      trace = TracePoint.new(:c_call) { |tp| calls += 1 if tp.method_id == :ancestors }
      trace.enable { get "/admin/resources/posts", params: {view_type: :table} }
      expect(response).to have_http_status :ok
      calls
    end

    ancestor_lists.call(1)
    expect(ancestor_lists.call(3)).to eq ancestor_lists.call(1)
  end
end
