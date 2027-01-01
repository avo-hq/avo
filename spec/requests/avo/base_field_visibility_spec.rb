require "rails_helper"

RSpec.describe Avo::Fields::BaseField, type: :model do
  describe "hide_on and show_on" do
    let(:views) { %i[index show new edit] }

    def visible_views(field) = views.select { |view| field.visible_in_view?(view:) }

    it "take :all inside an array" do
      field = described_class.new(:title, hide_on: [:all])
      expect(visible_views(field)).to be_empty

      field.show_on([:all])
      expect(visible_views(field)).to eq views
    end
  end
end
