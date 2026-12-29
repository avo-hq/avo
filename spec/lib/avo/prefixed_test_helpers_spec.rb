require "rails_helper"

RSpec.describe Avo::PrefixedTestHelpers do
  it "hands positional arguments, keywords and blocks to the helper" do
    helpers = Class.new {
      include Avo::PrefixedTestHelpers

      def click_tab(*args, **kwargs, &block) = [args, kwargs, block.call]
    }.new

    expect(helpers.avo_click_tab("Main", within: 1) { :block }).to eq [["Main"], {within: 1}, :block]
  end
end
