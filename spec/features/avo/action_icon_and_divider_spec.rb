require "rails_helper"

RSpec.describe "action icon and divider", type: :feature do
  describe "icon and divider" do
    it "Viewing actions with icon and divider" do
      visit "admin/resources/users"

      expect(page).to have_css("button[data-action='click->toggle#togglePanel']")

      # Stroke caps live on the root <svg>, not on each <path> — match by path data only.
      expect(page).to have_css("path[d*='M20 8h-2a2']", visible: false) # Tabler world-map (ToggleInactive action)
      expect(page).to have_css("path[d*='M5 12l6 6']", visible: false) # Tabler arrow-left (DownloadFile action)
      expect(page).to have_css("[data-component-name='avo/divider_component']", visible: false)
    end

    it "shows a name built from the record as text beside the icon" do
      fish = create :fish, name: "<img src=x onerror=alert(1)>"
      allow(Avo::Actions::ReleaseFish).to receive(:name).and_return(-> { "Release #{record&.name}" })

      visit "/admin/resources/fish/#{fish.id}"

      link = find("a[data-action-name^='Release']", visible: :all)

      expect(link).to have_no_css("img", visible: :all)
      expect(link.text(:all)).to eq "Release <img src=x onerror=alert(1)>"
      expect(link).to have_css("svg", visible: :all)
    end

    it "renders the markup of a name that is a safe string, with the record text inside it as text" do
      fish = create :fish, name: "<img src=x onerror=alert(1)>"
      allow(Avo::Actions::ReleaseFish).to receive(:name).and_return(-> { safe_join(["Release ", tag.strong(record.name)]) })

      visit "/admin/resources/fish/#{fish.id}"

      link = find("a[data-action-name^='Release']", visible: :all)

      expect(link.find("strong", visible: :all).text(:all)).to eq "<img src=x onerror=alert(1)>"
    end
  end
end
