require "rails_helper"

RSpec.describe Avo::Resources::ResourceManager do
  subject(:manager) { described_class.build }

  it "discovers sibling resources newest first, before their subclasses" do
    first = Class.new(Avo::BaseResource)
    second = Class.new(Avo::BaseResource)
    child = Class.new(second)
    resources = [first, second, child]

    expect(described_class.fetch_resources & resources).to eq([second, first, child])
  ensure
    resources.each(&:abstract_resource!)
  end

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
      manager.get_resource("User")
      manager.get_resource_by_model_class(User)
      manager.resources = [Avo::Resources::Post]

      expect(manager.valid_resources).to eq([Avo::Resources::Post])
      expect(manager.get_resource("User")).to be_nil
      expect(manager.get_resource_by_model_class(User)).to be_nil
    end
  end

  describe "resource lookups" do
    it "scan the resource list once per name, also for a name with no resource" do
      allow(manager).to receive(:resources).and_call_original

      2.times { expect(manager.get_resource("User")).to eq(Avo::Resources::User) }
      2.times { expect(manager.get_resource("")).to be_nil }

      expect(manager).to have_received(:resources).twice
    end

    it "scan the resource list once per model" do
      allow(manager).to receive(:valid_resources).and_call_original

      2.times { expect(manager.get_resource_by_model_class(Team)).to eq(Avo::Resources::Team) }

      expect(manager).to have_received(:valid_resources).once
    end
  end
end
