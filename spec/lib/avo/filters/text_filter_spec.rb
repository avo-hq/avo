# frozen_string_literal: true

require "rails_helper"

RSpec.describe Avo::Filters::TextFilter do
  describe "#selected_value" do
    it "returns the applied value" do
      expect(Avo::Filters::NameFilter.new.selected_value("Avo::Filters::NameFilter" => "Avo")).to eq "Avo"
    end

    it "falls back to the default" do
      expect(Avo::Filters::NameFilter.new.selected_value({})).to be_nil
    end
  end
end
