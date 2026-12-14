require "rails_helper"

RSpec.describe "Array field panel", type: :request do
  let(:admin_user) { create :user, roles: {admin: true} }
  let(:course) { create :course }
  let(:panel_path) { "/admin/resources/courses/#{course.to_param}/attendees" }

  before do
    login_as admin_user
    Avo::Resources::Course.with_temporary_items do
      field :id, as: :id
      field :attendees, as: :array, name: "Guests"
    end
  end

  after { Avo::Resources::Course.restore_items_from_backup }

  let(:panel) do
    get "#{panel_path}?turbo_frame=has_many_field_show_attendees&view=show", headers: {"Turbo-Frame" => "has_many_field_show_attendees"}

    Nokogiri::HTML(response.body).at_css("[data-component-name='avo/views/resource_index_component']")
  end

  it "is titled with the field's name, and so is its Create button" do
    allow(Avo::Resources::Attendee).to receive(:writable).and_return(true)

    expect(panel.at_css(".panel__header").text).to include("Guests", "Create new guest")
  end

  it "leaves the keyboard shortcuts to the page it sits on" do
    allow_any_instance_of(Avo::Resources::Attendee).to receive(:actions) do |resource|
      resource.action Avo::Actions::Test::Query
    end
    allow(Avo::Resources::Attendee).to receive(:writable).and_return(true)

    expect(panel["data-controller"].split).not_to include("index-row-navigator", "index-scroll")
    expect(panel.css("[data-hotkey], [data-index-row-navigator-target]")).to be_empty
  end

  it "lists its records right away when the resource loads its index lazily" do
    allow(Avo::Resources::Attendee).to receive(:index_view_loading).and_return(:lazy)

    expect(panel.css("table tbody tr")).to be_present
  end

  it "leads back to the parent record when it is opened as a page" do
    get panel_path

    page = Nokogiri::HTML(response.body)
    parent_path = "/admin/resources/courses/#{course.to_param}"
    expect(page.css("[class*=breadcrumb] a").map { |link| link["href"] }).to include(parent_path)
    expect(page.css("a").find { |link| link.text.include?(I18n.t("avo.go_back")) }["href"]).to eq(parent_path)
  end
end
