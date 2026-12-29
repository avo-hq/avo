require "rails_helper"

RSpec.describe "Media library", type: :system do
  it "can still browse for files after the page refreshes itself" do
    visit "/admin/media-library"
    expect(page).to have_css("#media-library-file-upload", visible: :all)

    # What the uploader does when its uploads end
    page.execute_script <<~JS
      document.addEventListener("turbo:render", () => { document.body.dataset.refreshed = true }, { once: true })
      document.body.insertAdjacentHTML("beforeend", '<turbo-stream action="refresh" method="morph" render="morph"></turbo-stream>')
    JS

    expect(page).to have_css("body[data-refreshed]")
    expect(page).to have_css("#media-library-file-upload", visible: :all, count: 1)
  end
end
