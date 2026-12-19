require "rails_helper"

RSpec.describe Avo::ExecutionContext do
  # Ruby warns once a class's instances take 8 different instance variable layouts
  # ("reached 8 shape variations"); past that, instance variable reads get slower.
  # Callers pass different keys in different orders, so every context sets the same variables in the same order.
  it "gives contexts the same instance variables whichever keys a caller passes, in whatever order" do
    target = -> {}

    layouts = [
      described_class.new(target:),
      described_class.new(target:, record: 1, resource: 2, view: 3),
      described_class.new(target:, view: 3, resource: 2, record: 1),
      described_class.new(target:, query: 1, parent: 2),
      described_class.new(target:, params: {}, arguments: {}, parent_record: 1)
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
end
