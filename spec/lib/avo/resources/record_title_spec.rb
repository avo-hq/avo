require "rails_helper"

RSpec.describe "Resource#record_title" do
  # A record shaped like the ones titles are read off: it answers the fallback chain and
  # has an id. A Struct stands in so the test does not depend on a dummy model's columns.
  let(:record) do
    Struct.new(:name, :title, :label, :id) do
      def to_param = id.to_s
    end.new("Ada", "Countess", "Analyst", 7)
  end

  after do
    Avo::Resources::Post.restore_items_from_backup
    Avo::Current.interface = :ui
  end

  def resource_with(title:)
    Avo::Resources::Post.new(record: record).tap { |resource| resource.title = title }
  end

  describe "the existing behavior, unchanged" do
    it "prefers name from the fallback chain when no title is configured" do
      expect(resource_with(title: nil).record_title).to eq "Ada"
    end

    it "falls through the chain on a blank earlier candidate" do
      record.name = nil

      expect(resource_with(title: nil).record_title).to eq "Countess"
    end

    it "falls back to the param when the whole chain is empty" do
      record.name = nil
      record.title = nil
      record.label = nil

      expect(resource_with(title: nil).record_title).to eq "7"
    end

    it "reads a symbol title off the record" do
      expect(resource_with(title: :label).record_title).to eq "Analyst"
    end

    it "executes a proc title" do
      expect(resource_with(title: -> { "computed" }).record_title).to eq "computed"
    end

    # The shape belongs_to lookup lists and the association picker build once per option:
    # a bare resource whose fields were never detected. Its holder is empty rather than
    # absent, so a field-derived title would resolve against nothing and silently return
    # an id — every dropdown label collapsing at once, with no error to notice.
    it "returns a real title on a resource whose fields were never detected" do
      resource = Avo::Resources::Post.new(record: record)

      expect(resource.items_holder.items).to be_empty
      expect(resource.record_title).to eq "Ada"
    end
  end

  describe "the reachability seam" do
    # Core always answers true. A plugin that restricts what a user may reach overrides
    # this, which is what keeps a restricted attribute out of search results, breadcrumbs,
    # record links and the association picker without teaching each of them separately.
    it "answers true for any attribute by default" do
      expect(resource_with(title: nil).title_attribute_reachable?(:name)).to be(true)
    end

    it "skips an unreachable candidate and continues down the chain" do
      resource = resource_with(title: nil)
      allow(resource).to receive(:title_attribute_reachable?).and_return(true)
      allow(resource).to receive(:title_attribute_reachable?).with(:name).and_return(false)

      expect(resource.record_title).to eq "Countess"
    end

    it "falls back to the param when every candidate is unreachable" do
      resource = resource_with(title: nil)
      allow(resource).to receive(:title_attribute_reachable?).and_return(false)

      expect(resource.record_title).to eq "7"
    end

    it "falls back to the param when a symbol title names an unreachable attribute" do
      resource = resource_with(title: :label)
      allow(resource).to receive(:title_attribute_reachable?).with(:label).and_return(false)

      expect(resource.record_title).to eq "7"
    end
  end

  describe "the title code seam" do
    it "returns the param and never calls a proc title the seam refuses" do
      called = false
      resource = resource_with(title: -> { called = true })
      allow(resource).to receive(:title_code_runnable?).and_return(false)

      expect(resource.record_title).to eq "7"
      expect(called).to be(false)
    end

    it "returns the param for a symbol title the seam refuses, even one a field declares" do
      Avo::Resources::Post.with_temporary_items { field :name, as: :text }
      resource = resource_with(title: :name).detect_fields
      allow(resource).to receive(:title_code_runnable?).and_return(false)

      expect(resource.record_title).to eq "7"
    end
  end

  describe "visible items" do
    it "answers each interface separately on one resource instance" do
      Avo::Resources::Post.with_temporary_items do
        field :id, as: :id
        field :name, as: :text, visible: -> { Avo::Current.interface == :ui }
      end
      resource = Avo::Resources::Post.new(record: record, view: :show).detect_fields

      Avo::Current.interface = :ui
      expect(resource.visible_items.map(&:id)).to include(:name)

      Avo::Current.interface = :api
      expect(resource.visible_items.map(&:id)).not_to include(:name)
    end
  end
end
