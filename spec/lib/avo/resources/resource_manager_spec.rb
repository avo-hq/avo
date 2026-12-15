require "rails_helper"

RSpec.describe Avo::Resources::ResourceManager do
  subject(:manager) { described_class.build }

  describe "#valid_resources" do
    it "sorts the resources once per locale, by their name in that locale" do
      sorts = 0
      allow(Avo::Resources::User).to receive(:name) do
        sorts += 1
        (I18n.locale == :pt) ? "Aaa" : "User"
      end

      2.times { expect(manager.valid_resources.first).not_to eq(Avo::Resources::User) }
      expect(sorts).to eq(1)

      I18n.with_locale(:pt) { expect(manager.valid_resources.first).to eq(Avo::Resources::User) }
    end

    it "follows a resource list that is assigned later" do
      manager.valid_resources
      manager.resources = [Avo::Resources::Post]

      expect(manager.valid_resources).to eq([Avo::Resources::Post])
    end
  end
end
