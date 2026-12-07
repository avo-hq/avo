require "rails_helper"

RSpec.describe "action icon and divider", type: :feature do
  describe "icon and divider" do
    it "Viewing actions with icon and divider" do
      visit "admin/resources/users"

      expect(page).to have_css("button[data-action='click->toggle#togglePanel']")

      expect(page).to have_css("path[stroke-linecap='round'][stroke-linejoin='round'][d*='M3.055 11']")
      expect(page).to have_css("path[stroke-linecap='round'][stroke-linejoin='round'][d*='M10.5 19.5']")

      expect(page).to have_css("[data-component-name='avo/divider_component']")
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
  end
end
