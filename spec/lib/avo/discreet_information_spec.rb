# frozen_string_literal: true

require "rails_helper"

RSpec.describe Avo::DiscreetInformation do
  describe "#items" do
    it "shows the timestamp a record has when the other one is blank" do
      created_at = Time.utc(2024, 1, 2, 3, 4, 5)
      resource = Avo::Resources::Event.new(record: Event.new(created_at:, updated_at: nil), view: :show)

      title = described_class.new(resource:).items.sole[:title]

      expect(title).to include "2024-01-02 03:04:05"
      expect(title).not_to include I18n.t("avo.updated_at_timestamp", updated_at: "")
    end
  end
end
