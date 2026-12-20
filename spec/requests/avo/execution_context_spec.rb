require "rails_helper"

RSpec.describe Avo::ExecutionContext do
  describe "include:" do
    let(:shouting) do
      Module.new do
        def shout(text) = text.upcase
      end
    end

    it "makes the modules' methods available to the block" do
      expect(described_class.new(target: -> { shout("hi") }, include: [shouting]).handle).to eq "HI"
    end

    it "keeps the modules out of every other context" do
      described_class.new(target: -> {}, include: [shouting]).handle

      expect(described_class.ancestors).not_to include shouting
      expect { described_class.new(target: -> { shout("hi") }).handle }.to raise_error(NoMethodError, /shout/)
    end

    it "keeps the context's own methods ahead of the modules'" do
      app_helper = Module.new { def current_user = :from_the_helper }

      Avo::Current.set(user: :admin) do
        expect(described_class.new(target: -> { current_user }, include: [app_helper]).handle).to eq :admin
      end
    end

    it "builds one class per list of modules and reuses it" do
      first = described_class.new(target: -> {}, include: [shouting])
      second = described_class.new(target: -> {}, include: [shouting])

      expect(first.class).to be(second.class)
      expect(first).to be_a described_class
    end

    it "keeps the subclass a context of the same kind" do
      expect(Avo::FieldsExecutionContext.new(target: -> {}, include: [shouting])).to be_a Avo::FieldsExecutionContext
    end
  end
end
