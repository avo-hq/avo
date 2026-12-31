require "rails_helper"

RSpec.describe Avo::Fields::LocationField do
  describe "#fill_field" do
    it "clears a single-column location when given nil" do
      record = Struct.new(:coordinates).new(["47.1", "27.6"])
      field = described_class.new(:coordinates)

      field.fill_field(record, :coordinates, nil, {})

      expect(record.coordinates).to eq []
    end
  end
end
