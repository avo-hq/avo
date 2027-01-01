require "rails_helper"

RSpec.describe Avo::Views::ResourceIndexComponent, type: :component do
  let(:resource) { Avo::Resources::User.new(view: Avo::ViewInquirer.new("index")) }
  let(:component) { described_class.new(resource:, resources: []) }

  describe "#render_cards_component" do
    before do
      allow(Avo.plugin_manager).to receive(:installed?).and_call_original
    end

    it "does not try to discover cards without the dashboards plugin" do
      allow(Avo.plugin_manager).to receive(:installed?).with("avo-dashboards").and_return(false)

      expect(component.render_cards_component).to be_nil
    end

    {default: 3, configured: 6}.each do |setting, columns|
      it "passes the #{setting} column count to the dashboard grid" do
        allow(Avo.plugin_manager).to receive(:installed?).with("avo-dashboards").and_return(true)
        stub_const("Avo::Dashboards::BaseDashboard", Struct.new(:grid_cols) do
          def classes = "dashboard-grid--cols-#{grid_cols}"
        end)
        stub_const("Avo::CardsComponent", Data.define(:cards, :classes))
        resource.define_singleton_method(:detect_cards) { self }
        resource.define_singleton_method(:visible_cards) { [:orders] }
        resource.grid_cols = columns if setting == :configured

        expect(component).to receive(:render).with(have_attributes(cards: [:orders], classes: "pb-4 dashboard-grid--cols-#{columns}"))
        component.render_cards_component
      end
    end
  end

  describe "#show_toolbar_row?" do
    it "skips the row when it would hold no search box, filters or view buttons" do
      stores = described_class.new(resource: Avo::Resources::Store.new(view: Avo::ViewInquirer.new("index")), resources: [])

      expect(stores.send(:show_toolbar_row?)).to be(false)
    end

    it "keeps the row for a resource with search" do
      allow(component).to receive(:authorized_to_search?).and_return(true)

      expect(component.send(:show_toolbar_row?)).to be(true)
    end
  end

  describe "#can_render_scopes?" do
    before do
      allow(Avo.plugin_manager).to receive(:installed?).and_call_original
      allow(Avo.plugin_manager).to receive(:installed?).with("avo-scopes").and_return(true)
    end

    it "returns false when there are no scopes" do
      expect(component.send(:can_render_scopes?)).to be(false)
    end

    it "returns true when scopes are present" do
      component_with_scopes = described_class.new(resource:, resources: [], scopes: [:all])

      expect(component_with_scopes.send(:can_render_scopes?)).to be(true)
    end
  end
end
