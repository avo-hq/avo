require "rails_helper"

RSpec.describe "Record previews", type: :system do
  let!(:team) { create :team, team_members: [admin], description: "xyz123", color: "#cc00cc" }

  it "opens the preview" do
    visit "/admin/resources/teams"
    within find("[data-resource-id='#{team.id}'] [data-field-id='preview'][data-field-type='preview']") do
      expect(page).to have_css("svg.block.h-6.text-content-secondary")
      find('a[title="View team"]').hover
    end

    expect(page).to have_css("#tippy-1")

    within find("#tippy-1") do
      expect(page).to have_text "Description"
      expect(page).to have_text "xyz123"
      expect(page).to have_text "Color"
      expect(page).to have_text "#cc00cc"
    end
  end

  it "closes when the preview fails to load" do
    visit "/admin/resources/teams"
    page.driver.url_blocklist = [/preview/]
    find("[data-resource-id='#{team.id}'] [data-field-id='preview'] a[title='View team']").hover
    sleep 0.5

    expect(page).to have_no_css("[data-tippy-root]")
  end

  it "stays open when an earlier hover's request fails" do
    visit "/admin/resources/teams"
    page.execute_script <<~JS
      const { fetch } = window
      let previews = 0
      window.fetch = (url, ...args) => {
        if (!String(url).includes("preview")) return fetch(url, ...args)
        previews += 1
        if (previews > 1) return fetch(url, ...args)
        return new Promise((_, reject) => { window.failFirstPreview = reject })
      }
    JS
    preview = find("[data-resource-id='#{team.id}'] [data-field-id='preview'] a[title='View team']")

    preview.hover
    expect(page).to have_css("[data-tippy-root]")
    find("[data-resource-id='#{team.id}'] [data-field-id='id']").hover
    expect(page).to have_no_css("[data-tippy-root]")
    preview.hover
    expect(page).to have_css("[data-tippy-root]", text: "#cc00cc")
    page.execute_script "window.failFirstPreview(new Error())"
    sleep 0.5

    expect(page).to have_css("[data-tippy-root]", text: "#cc00cc")
  end
end
