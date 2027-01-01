require "rails_helper"

RSpec.describe Avo::ExecutionContext do
  # Ruby warns once a class's instances take 8 instance variable layouts ("reached 8 shape variations"), and reads
  # get slower past that. Callers, add-ons included, pass different keys in different orders.
  it "gives contexts the same instance variables whichever keys a caller passes, in whatever order" do
    target = -> {}

    layouts = [
      described_class.new(target:),
      described_class.new(target:, record: 1, resource: 2, view: 3),
      described_class.new(target:, view: 3, resource: 2, record: 1),
      described_class.new(target:, query: 1, parent: 2),
      described_class.new(target:, params: {}, arguments: {}, parent_record: 1),
      described_class.new(target:, dashboard: 1, card: 2, page: 3)
    ].map(&:instance_variables)

    expect(layouts.uniq.size).to eq 1
  end

  it "still exposes the keys a caller passes, as methods and as instance variables" do
    context = described_class.new(target: -> { [record, @resource, view] }, record: :a, resource: :b, view: :c)

    expect(context.handle).to eq [:a, :b, :c]
  end

  it "takes keys it doesn't know about" do
    expect(described_class.new(target: -> { [shoe_size, @shoe_size] }, shoe_size: 11).handle).to eq [11, 11]
  end

  describe "#compile_ransack_attributes_for" do
    it "matches any allowed text column without applying LIKE to arrays or numbers" do
      allow(Course).to receive(:ransackable_attributes).and_return(%w[name country skills id])
      by_name = create(:course, name: "Glassmaking", country: "Italy", city: "Rome")
      by_country = create(:course, name: "Drawing", country: "Glassland", city: "Lake")
      create(:course, name: "Painting", country: "France", city: "Glassville")

      search = -> { query.ransack(compile_ransack_attributes_for(Course)).result }
      results = described_class.new(target: search, query: Course.all, q: "glass", params: {q: " glass "}).handle
      expect(results).to contain_exactly(by_name, by_country)
    end

    it "does not silently return every row when no column supports text search" do
      allow(Course).to receive(:ransackable_attributes).and_return(%w[id skills])
      search = -> { compile_ransack_attributes_for(Course) }
      expect { described_class.new(target: search, q: "glass").handle }.to raise_error(ArgumentError, /Course/)
    end
  end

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
