require "rails_helper"

RSpec.describe "Index pagination params", type: :request do
  let(:admin_user) { create :user, roles: {admin: true} }
  let(:per_page) { Avo.configuration.per_page }

  before do
    login_as admin_user
    create_list :user, per_page + 1
  end

  it "falls back to the default per_page when it is not a number" do
    get "/admin/resources/users", params: {per_page: "abc"}

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("1-#{per_page}")
    expect(cookies[:per_page]).to eq per_page.to_s
  end

  it "falls back to the first page when page is not a number" do
    get "/admin/resources/users", params: {page: "abc"}

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("1-#{per_page}")
  end

  it "ignores a search text and a sort column that are not strings" do
    [{q: ["a"]}, {sort_by: ["first_name"]}].each do |params|
      get "/admin/resources/users", params: params

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("1-#{per_page}")
    end
  end

  it "ignores a per_page cookie that is not a number" do
    cookies[:per_page] = "abc"

    get "/admin/resources/users"

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("1-#{per_page}")
  end

  it "falls back to the defaults on an association index" do
    person = create :person, spouses: create_list(:spouse, Avo.configuration.via_per_page + 1)

    get "/admin/resources/people/#{person.id}/spouses",
      params: {turbo_frame: "has_many_field_show_spouses", per_page: "abc", page: "abc"}

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("1-#{Avo.configuration.via_per_page}")
  end

  describe "a per_page above every page size the picker offers" do
    let(:person) { create :person, spouses: create_list(:spouse, 10) }
    let(:spouses_path) { "/admin/resources/people/#{person.id}/spouses" }
    let(:spouses_frame) { {turbo_frame: "has_many_field_show_spouses"} }

    before { allow(Avo.configuration).to receive_messages(per_page_steps: [3, 9], per_page: 3) }

    def rows
      Nokogiri::HTML(response.body).css("tr[data-record-id]").size
    end

    it "shows the largest step and keeps that in the cookie" do
      get "/admin/resources/users", params: {per_page: 10_000_000}

      expect(rows).to eq 9
      expect(cookies[:per_page]).to eq "9"
    end

    it "shows the largest step when the cookie already holds more" do
      cookies[:per_page] = "10000000"

      get "/admin/resources/users"

      expect(rows).to eq 9
    end

    it "shows the largest step on an association index" do
      get spouses_path, params: {**spouses_frame, per_page: 10_000_000}

      expect(rows).to eq 9
    end

    context "with session persistence" do
      before { allow(Avo.configuration).to receive(:persistence).and_return({driver: :session}) }

      it "shows the largest step on later visits to the index" do
        get "/admin/resources/users", params: {per_page: 10_000_000}
        get "/admin/resources/users"

        expect(rows).to eq 9
      end

      it "shows the largest step on later visits to an association index" do
        get spouses_path, params: {**spouses_frame, per_page: 10_000_000}
        get spouses_path, params: spouses_frame

        expect(rows).to eq 9
      end
    end

    context "when an association's picker lists a page size above every step" do
      it "shows the index page size when that is the largest" do
        allow(Avo.configuration).to receive_messages(per_page_steps: [1], per_page: 9)

        get spouses_path, params: {**spouses_frame, per_page: 10_000_000}

        expect(rows).to eq 9
      end

      it "shows the association's own page size when that is the largest" do
        allow(Avo.configuration).to receive_messages(per_page_steps: [1], per_page: 5)

        get spouses_path, params: {**spouses_frame, per_page: 10_000_000}

        expect(rows).to eq Avo.configuration.via_per_page
      end
    end
  end
end
