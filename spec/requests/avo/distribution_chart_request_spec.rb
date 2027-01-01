# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Distribution chart", type: :request do
  let(:admin_user) { create :user, roles: {admin: true} }

  before { login_as admin_user }

  # The rows of the summary list, top to bottom, as [label, count].
  def summary_rows(field_id)
    Nokogiri::HTML(response.body).css("##{field_id}-summary li").map do |row|
      row.css("div").map { |cell| cell.text.strip }.reject(&:empty?)
    end
  end

  it "adds up the counts of blank values, which share a label" do
    create_list :project, 2, status: nil
    create_list :project, 3, status: ""
    create_list :project, 4, status: "closed"

    get "/admin/projects/status/distribution_chart"

    expect(response).to have_http_status(:ok)
    expect(summary_rows(:status)).to eq [["—", "5"], ["closed", "4"]]
  end

  it "adds up the counts of associated records with the same title" do
    first_namesake = create :user, first_name: "Alex", last_name: "Doe"
    second_namesake = create :user, first_name: "Alex", last_name: "Doe"
    create_list :project, 2, user: first_namesake
    create_list :project, 3, user: second_namesake

    get "/admin/projects/user/distribution_chart"

    expect(response).to have_http_status(:ok)
    expect(summary_rows(:user)).to include ["Alex Doe", "5"]
  end

  # A class built from the color never compiles for colors Tailwind has not seen, such as a theme's.
  it "paints each legend dot in its slice's color" do
    create :project, status: "closed"

    get "/admin/projects/status/distribution_chart"

    dot = Nokogiri::HTML(response.body).at_css("#status-summary li .rounded-full")
    expect(dot["style"]).to eq "background-color: var(--chart-color-1, #{Avo.configuration.appearance.chart_colors.first})"
  end

  it "is not found for a resource that does not exist" do
    get "/admin/summary/nope", params: {field_id: "status"}
    expect(response).to have_http_status(:not_found)

    get "/admin/nope/status/distribution_chart"
    expect(response).to have_http_status(:not_found)
  end
end
