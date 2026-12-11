require "rails_helper"

# Avo 3 runs on pagy 7 to 9 and on pagy 43, which changed its whole API (see Avo::PagyCompat).
RSpec.describe "Pagination", type: :request do
  let(:admin_user) { create :user, roles: {admin: true} }

  before { login_as admin_user }

  def current_page
    response.body[/aria-current="page"[^>]*>(\d+)</, 1]
  end

  it "shows the first page when the page is out of range" do
    create_list :fish, 2

    get "/admin/resources/fish", params: {page: 99, per_page: 1}

    expect(response).to have_http_status(:ok)
    expect(current_page).to eq "1"
  end

  it "shows pagy texts in the locale of the request" do
    create_list :fish, 2

    get "/admin/resources/fish", params: {force_locale: "fr", per_page: 1}

    expect(response.body).to include "Affichage des"
  end

  # Pagy 43 keeps its locale in a thread variable, which the host app's own pages read too.
  it "leaves the pagy locale of the thread as it was", if: Avo::PagyCompat.pagy_43? do
    create_list :fish, 2

    get "/admin/resources/fish", params: {force_locale: "fr", per_page: 1}

    expect(Pagy::I18n.locale).to eq "en"
  end

  it "falls back to the default per_page when it is not a number" do
    get "/admin/resources/users", params: {per_page: "abc"}

    expect(response).to have_http_status(:ok)
    expect(cookies[:per_page]).to eq Avo.configuration.per_page.to_s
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
      create_list :user, 9

      get "/admin/resources/users", params: {per_page: 10_000_000}

      expect(rows).to eq 9
      expect(cookies[:per_page]).to eq "9"
    end

    it "shows the largest step when the cookie already holds more" do
      create_list :user, 9
      cookies[:per_page] = "10000000"

      get "/admin/resources/users"

      expect(rows).to eq 9
    end

    it "shows the largest step on an association index" do
      get spouses_path, params: {**spouses_frame, per_page: 10_000_000}

      expect(rows).to eq 9
    end

    it "shows the largest step on later visits to an association index with session persistence" do
      allow(Avo.configuration).to receive(:persistence).and_return({driver: :session})

      get spouses_path, params: {**spouses_frame, per_page: 10_000_000}
      get spouses_path, params: spouses_frame

      expect(rows).to eq 9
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
