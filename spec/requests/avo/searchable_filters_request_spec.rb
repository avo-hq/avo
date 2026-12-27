# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Searchable filters", type: :request do
  let(:admin_user) { create :user, roles: {admin: true}, first_name: "Root", last_name: "Admin", email: "root@example.com" }
  let!(:author) { create :user, first_name: "Ana", last_name: "Ruiz" }
  let!(:other_author) { create :user, first_name: "Bogdan", last_name: "Pop" }
  let(:author_choice) { {"value" => author.id.to_s, "label" => "Ana Ruiz"} }

  before { login_as admin_user, scope: :user }

  # Stands in for a policy client that refuses one method.
  def deny(denied)
    allow_any_instance_of(Avo::Services::AuthorizationService).to receive(:authorize_action).and_wrap_original do |original, action, *args, **kwargs|
      raise Avo::NotAuthorizedError if action.to_sym == denied

      original.call(action, *args, **kwargs)
    end
  end

  def control(filter_class)
    Nokogiri::HTML(response.body).at_css("select[data-filter-class='#{filter_class}']")
  end

  def selected(filter_class)
    control(filter_class).css("option[selected]").map { |option| {"value" => option["value"], "label" => option.text} }
  end

  it "answers with the options the filter's own search finds" do
    get "/admin/resources/posts/filter_options/post_author_filter", params: {q: "ana"}

    expect(response.parsed_body).to eq([author_choice])
  end

  it "hands a search the first 200 characters of a very long text" do
    searched = nil
    allow_any_instance_of(Avo::Filters::PostAuthorFilter).to receive(:search_options) { |_filter, query| (searched = query) && [] }

    get "/admin/resources/posts/filter_options/post_author_filter", params: {q: "a" * 500}

    expect(searched.length).to eq 200
    # What a gem's filter search reads
    expect(controller.params[:q].length).to eq 200
  end

  it "answers on an association's table" do
    get "/admin/resources/users/#{admin_user.to_param}/posts/filter_options/post_author_filter", params: {q: "ana"}

    expect(response.parsed_body).to eq([author_choice])
  end

  it "has no dynamic filter options without a gem that provides them" do
    get "/admin/resources/posts/filter_options/user", params: {q: "ana", dynamic: true}

    expect(response).to have_http_status(:not_found)
  end

  it "refuses whoever may not open the index" do
    deny :index

    get "/admin/resources/posts/filter_options/post_author_filter", params: {q: "ana"}

    expect(response).to have_http_status :forbidden
  end

  it "refuses whoever may not see the association" do
    allow(Avo.configuration).to receive(:authorization_enabled?).and_return(true)
    allow_any_instance_of(Avo::Services::AuthorizationService).to receive(:has_method?).and_return(true)
    deny :view_posts?

    get "/admin/resources/users/#{admin_user.to_param}/posts/filter_options/post_author_filter", params: {q: "ana"}

    expect(response).to have_http_status :forbidden
  end

  it "does not find a filter the resource does not declare, or one without a search" do
    get "/admin/resources/users/filter_options/post_author_filter"
    expect(response).to have_http_status :not_found

    get "/admin/resources/posts/filter_options/post_status_filter"
    expect(response).to have_http_status :not_found
  end

  it "does not find a filter hidden from the user" do
    allow(Avo::Filters::PostAuthorFilter).to receive(:visible).and_return(-> { false })

    get "/admin/resources/posts/filter_options/post_author_filter"

    expect(response).to have_http_status :not_found
  end

  it "raises when two searched filters share a URL name, naming both" do
    clash = Class.new(Avo::Filters::PostAuthorFilter) { def self.to_param = "post_author_filter" }
    stub_const("Avo::Filters::Clash", clash)
    allow_any_instance_of(Avo::Resources::Post).to receive(:filters) do |resource|
      resource.filter Avo::Filters::PostAuthorFilter
      resource.filter Avo::Filters::Clash
    end

    expect { get "/admin/resources/posts" }
      .to raise_error(/"post_author_filter" <- Avo::Filters::PostAuthorFilter, Avo::Filters::Clash.*self\.to_param/)
  end

  it "searches past a filter without a search that has the same URL name" do
    plain = Class.new(Avo::Filters::SelectFilter) { def self.to_param = "post_author_filter" }
    stub_const("Avo::Filters::Plain", plain)
    allow_any_instance_of(Avo::Resources::Post).to receive(:filters) do |resource|
      resource.filter Avo::Filters::Plain
      resource.filter Avo::Filters::PostAuthorFilter
    end

    get "/admin/resources/posts/filter_options/post_author_filter", params: {q: "ana"}

    expect(response.parsed_body).to eq([author_choice])
  end

  it "searches this app, whatever the page's params say" do
    get "/admin/resources/posts", params: {script_name: "//evil.example", view_type: "table"}

    url = control("Avo::Filters::PostAuthorFilter").parent["data-searchable-select-search-url-value"]
    expect(url).to start_with("/admin/resources/posts/filter_options/post_author_filter?")
  end

  it "keeps rendering a filter that inherits from BaseFilter" do
    stub_const("Avo::Filters::Plain", Class.new(Avo::Filters::BaseFilter) { def options = {one: "One"} })
    allow_any_instance_of(Avo::Resources::Post).to receive(:filters) { |resource| resource.filter Avo::Filters::Plain }

    get "/admin/resources/posts"

    expect(response.body).to include "<option value=\"one\">One</option>"
  end

  it "shows an applied value by its label, and by itself when nothing labels it" do
    get "/admin/resources/posts", params: {encoded_filters: Avo::Filters::BaseFilter.encode_filters("Avo::Filters::PostAuthorFilter" => author.id.to_s)}
    expect(selected("Avo::Filters::PostAuthorFilter")).to eq([author_choice])

    get "/admin/resources/posts", params: {encoded_filters: Avo::Filters::BaseFilter.encode_filters("Avo::Filters::PostAuthorFilter" => "0")}
    expect(selected("Avo::Filters::PostAuthorFilter")).to eq([{"value" => "0", "label" => "0"}])
  end
end
