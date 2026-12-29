require "rails_helper"

RSpec.describe Avo::ItemGrapher do
  it "prints an item's name as text" do
    resource = Avo::Resources::Project.new(record: Project.new, view: :show)
    resource.detect_fields
    allow(resource.items.first).to receive(:name).and_return(%(<img src="x" onerror="alert(1)">))

    graph = Nokogiri::HTML.fragment(described_class.new(resource).render(view: :show))

    expect(graph.text).to include(%(<img src="x" onerror="alert(1)">))
    expect(graph.css("img")).to be_empty
  end

  it "renders nested items in the requested view" do
    field = Avo::Fields::TextField.new(:name, only_on: :edit)
    panel_class = stub_const("FakePanel", Struct.new(:items) {
      def hydrate(**) = self

      def visible_in_view?(view:) = true
    })
    resource = Struct.new(:items).new([panel_class.new([field])])

    expect(described_class.new(resource).render(view: :edit)).to include "TextField {Name} visible"
  end
end
