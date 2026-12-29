require "rails_helper"

RSpec.describe Avo::Fields::CodeField, type: :model do
  it "wraps lines unless line_wrapping is false" do
    expect(described_class.new(:css).line_wrapping).to be true
    expect(described_class.new(:css, line_wrapping: true).line_wrapping).to be true
    expect(described_class.new(:css, line_wrapping: false).line_wrapping).to be false
  end
end
