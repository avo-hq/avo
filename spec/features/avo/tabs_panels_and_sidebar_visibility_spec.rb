require "rails_helper"

RSpec.describe "TabsPanelsAndSidebarVisibility", type: :feature do
  after do
    Avo::Resources::Spouse.restore_items_from_backup
  end

  before do
    Avo::Resources::Spouse.with_temporary_items do
      panel do
        field :id, as: :id
        field :name, as: :text

        sidebar do
          card do
            field :hidden_field_inside_sidebar, as: :text, visible: -> {
              resource.record.name == "RSpec TabsPanelAndSidebarVisibility"
            }
          end
        end
      end

      tabs do
        field :hidden_field_inside_tabs, as: :text, visible: -> {
          resource.record.name == "RSpec TabsPanelAndSidebarVisibility"
        }

        tab title: "Hidden tab inside tabs" do
          field :hidden_field_inside_tabs_inside_tab, as: :text, visible: -> {
            resource.record.name == "RSpec TabsPanelAndSidebarVisibility"
          }

          panel do
            field :hidden_field_inside_tabs_inside_tab_inside_panel, as: :text, visible: -> {
              resource.record.name == "RSpec TabsPanelAndSidebarVisibility"
            }
          end
        end

        tab title: "Conditional hidden tab inside tabs", visible: -> { resource.record.name == "RSpec TabsPanelAndSidebarVisibility" } do
          field :hidden_field_inside_tabs_inside_conditional_tab, as: :text
        end
      end

      panel title: "Hidden panel", visible: -> { resource.record.name == "RSpec PanelVisibility" } do
        field :hidden_field_inside_panel, as: :text
      end

      tabs visible: -> { resource.record.name == "RSpec TabsPanelAndSidebarVisibility" } do
        field :hidden_field_inside_hidden_tabs, as: :text
      end
    end
  end

  describe "tabs" do
    let!(:visible_fields_spouse) { create :spouse, name: "RSpec TabsPanelAndSidebarVisibility" }
    let(:url_with_visible_fields_first_tab) {
      "/admin/resources/spouses/#{visible_fields_spouse.id}?active_tab_title=Hidden+field+inside+tabs&tab_turbo_frame=avo-tabgroup-2"
    }
    let(:url_with_visible_fields_second_tab) {
      "/admin/resources/spouses/#{visible_fields_spouse.id}?active_tab_title=Hidden+tab+inside+tabs&tab_turbo_frame=avo-tabgroup-2"
    }

    let!(:not_visible_fields_spouse) { create :spouse }
    let(:url_with_not_visible_fields) { "/admin/resources/spouses/#{not_visible_fields_spouse.id}" }

    context "none hidden" do
      it "find all tabs and fields" do
        visit url_with_visible_fields_first_tab
        expect(page).to have_text "Hidden field inside tabs"
        expect(page).to have_text "Hidden field inside sidebar"

        visit url_with_visible_fields_second_tab
        expect(page).to have_text "Hidden field inside tabs inside tab"
        expect(page).to have_text "Hidden field inside tabs inside tab inside panel"
        expect(page).to have_text "Hidden field inside sidebar"

        expect(page).to have_text "Hidden field inside hidden tabs"

        expect(page).to have_text "Conditional hidden tab inside tabs"
        expect(page).to have_text "Hidden field inside tabs inside conditional tab"
      end
    end

    context "all hidden" do
      it "don't find any tabs and fields" do
        visit url_with_not_visible_fields
        expect(page).not_to have_text "Hidden field inside tabs"
        expect(page).not_to have_text "Hidden field inside sidebar"
        expect(page).not_to have_text "Hidden field inside tabs inside tab"
        expect(page).not_to have_text "Hidden field inside tabs inside tab inside panel"
        expect(page).not_to have_text "Hidden field inside sidebar"

        expect(page).not_to have_text "Hidden field inside hidden tabs"

        expect(page).not_to have_text "Conditional hidden tab inside tabs"
        expect(page).not_to have_text "Hidden field inside tabs inside conditional tab"
      end
    end
  end

  describe "index table" do
    before do
      Avo::Resources::Spouse.with_temporary_items do
        panel do
          field :name, as: :text
          tabs do
            tab title: "Details" do
              field :inside_tabs, as: :text do
                "inside tabs"
              end
            end
          end
        end
      end
    end

    it "leaves out a field in tabs declared inside a panel, as it does for tabs at the root" do
      create :spouse

      visit "/admin/resources/spouses"

      expect(page).to have_css "th", text: "Name"
      expect(page).not_to have_css "th", text: "Inside tabs"
    end
  end

  describe "panels" do
    context "when panel should be visible" do
      let!(:visible_panel_fields_spouse) { create :spouse, name: "RSpec PanelVisibility" }
      let(:url_with_visible_fields) { "/admin/resources/spouses/#{visible_panel_fields_spouse.id}" }

      it "displays the field inside the panel" do
        visit "/admin/resources/spouses/#{visible_panel_fields_spouse.id}"
        expect(page).to have_text "Hidden panel"
        expect(page).to have_text "Hidden field inside panel"
      end
    end

    context "when panel should be hidden" do
      let!(:not_visible_panel_fields_spouse) { create :spouse }
      let(:url_with_not_visible_fields) { "/admin/resources/spouses/#{not_visible_panel_fields_spouse.id}" }

      it "does not display the field inside the panel" do
        visit url_with_not_visible_fields
        expect(page).not_to have_text "Hidden panel"
        expect(page).not_to have_text "Hidden field inside panel"
      end
    end
  end
end
