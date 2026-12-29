require "rails_helper"

RSpec.describe "Accessible names", type: :request do
  before { login_as create(:user, roles: {admin: true}) }

  def page_at(path)
    get path

    expect(response).to have_http_status(:ok)
    Nokogiri::HTML5(response.body, max_errors: 100)
  end

  # Tippy removes the title of these when it builds their tooltip, so the title can't be their name.
  it "names the icon-only links and the filter selects of an index" do
    create :post
    page = page_at("/admin/resources/posts")
    expect(page.css("[data-control^='view-type-toggle']").map { |link| link["aria-label"] })
      .to include I18n.t("avo.switch_to_view", view_type: :grid)

    selects = page_at("/admin/resources/users").css("select[id^='avo_filters_']")
    expect(selects).not_to be_empty
    expect(selects.map { |select| select["aria-label"] }).to all be_present
  end

  it "names the editor of a trix field" do
    page = page_at("/admin/resources/posts/new")

    expect(page.at_css("trix-editor")["aria-label"]).to eq "Body"
  end
end
