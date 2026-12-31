require "rails_helper"

RSpec.describe "Accessible names", :aggregate_failures, type: :request do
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
    expect(page.at_css("select#avo_filters_published_status")["aria-label"]).to eq "Published status"
    expect(page.at_css("select#avo_filters_status")["aria-label"]).to eq "Status"

    users = page_at("/admin/resources/users")
    expect(users.at_css("[data-controller='date-time-filter'] button#reset")["aria-label"]).to eq "Reset"
  end

  it "names the icon-only links of a record" do
    project = create :project, name: "Rocket"
    project.files.attach(io: StringIO.new("hello"), filename: "notes.txt", content_type: "text/plain")
    page = page_at("/admin/resources/projects/#{project.to_param}")

    expect(page.css("a[aria-label]").map { |link| link["aria-label"] })
      .to include("View Rocket on site", I18n.t("avo.download_file"), I18n.t("avo.delete_file", item: "notes.txt"))

    edit = page_at("/admin/resources/projects/#{project.to_param}/edit")
    expect(edit.at_css("[data-button='add-row']")["aria-label"]).to eq "New item"
  end

  it "names the copy button and the reset buttons of time and datetime fields" do
    users = page_at("/admin/resources/users")
    expect(users.css("[data-clipboard-target='button']").map { |button| button["aria-label"] }).to eq [I18n.t("avo.copy")]

    project = page_at("/admin/resources/projects/new")
    expect(project.at_css("[data-controller='date-field'] button#reset")["aria-label"]).to eq "Reset"

    course = page_at("/admin/resources/courses/new")
    expect(course.at_css("[data-controller='date-field'] button#reset")["aria-label"]).to eq "Reset"
  end

  it "names the editor of a trix field" do
    page = page_at("/admin/resources/posts/new")

    expect(page.at_css("trix-editor")["aria-label"]).to eq "Body"
  end
end
