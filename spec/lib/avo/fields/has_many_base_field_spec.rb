require "rails_helper"

RSpec.describe Avo::Fields::HasManyField, type: :model do
  describe "#attach_using_checkbox_list?" do
    it "is enabled with attach_using: :checkbox_list" do
      field = described_class.new(:users, attach_using: :checkbox_list)

      expect(field.attach_using_checkbox_list?).to be true
    end

    it "accepts atach_using as a typo-tolerant alias" do
      field = described_class.new(:users, atach_using: :checkbox_list)

      expect(field.attach_using_checkbox_list?).to be true
    end

    it "defaults to false" do
      field = described_class.new(:users)

      expect(field.attach_using_checkbox_list?).to be false
    end
  end

  describe "#preview_on_index?" do
    it "defaults to false and stays hidden on the index" do
      field = described_class.new(:posts)

      expect(field.preview_on_index?).to be false
      expect(field.visible_in_view?(view: :index)).to be false
    end

    it "is enabled with preview_on_index: true and shows the field on the index" do
      field = described_class.new(:posts, preview_on_index: true)

      expect(field.preview_on_index?).to be true
      expect(field.visible_in_view?(view: :index)).to be true
    end

    it "accepts expandable_on_index as an alias" do
      field = described_class.new(:posts, expandable_on_index: true)

      expect(field.preview_on_index?).to be true
      expect(field.expandable_on_index?).to be true
    end

    it "is available on the habtm field" do
      field = Avo::Fields::HasAndBelongsToManyField.new(:teams, preview_on_index: true)

      expect(field.preview_on_index?).to be true
      expect(field.visible_in_view?(view: :index)).to be true
    end
  end

  describe "#preview_turbo_frame" do
    it "is unique per parent record" do
      first = described_class.new(:posts, preview_on_index: true).hydrate(record: instance_double("User", to_param: "1"))
      second = described_class.new(:posts, preview_on_index: true).hydrate(record: instance_double("User", to_param: "2"))

      expect(first.preview_turbo_frame).to eq "has_many_field_preview_posts_1"
      expect(second.preview_turbo_frame).to eq "has_many_field_preview_posts_2"
    end
  end

  describe "#preview_query_params" do
    it "asks the associations index for the stripped table preview" do
      field = described_class.new(:posts, preview_on_index: true).hydrate(record: instance_double("User", to_param: "1"))

      expect(field.preview_query_params).to include(
        view: :show,
        turbo_frame: "has_many_field_preview_posts_1",
        view_type: :table,
        association_preview: true
      )
    end
  end
end
