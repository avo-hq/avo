require "rails_helper"

RSpec.describe Avo::Resources::Items::Collaboration, type: :model do
  after { Avo::Resources::Person.restore_items_from_backup }

  def sidebar_items(view)
    Avo::Resources::Person.with_temporary_items do
      panel do
        field :name, as: :text
        sidebar { collaboration_timeline }
      end
    end

    resource = Avo::Resources::Person.new(view:, record: build(:person)).detect_fields
    panel = resource.visible_items.find { |item| item.is_a?(Avo::Resources::Items::Panel) }
    panel.items.select(&:is_sidebar?).flat_map { |sidebar| sidebar.hydrate(view:, resource:).visible_items }
  end

  %i[new create].each do |view|
    it "leaves a sidebar with no items on the #{view} form" do
      expect(sidebar_items(view)).to be_empty
    end
  end

  %i[show edit].each do |view|
    it "keeps the timeline in the sidebar on #{view}, where the record is saved" do
      expect(sidebar_items(view).size).to eq 1
    end
  end
end
