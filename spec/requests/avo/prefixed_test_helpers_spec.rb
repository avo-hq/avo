require "rails_helper"

RSpec.describe Avo::PrefixedTestHelpers do
  it "hands positional arguments, keywords and blocks to the helper" do
    helpers = Class.new {
      include Avo::PrefixedTestHelpers

      def click_tab(*args, **kwargs, &block) = [args, kwargs, block.call]
    }.new

    expect(helpers.avo_click_tab("Main", within: 1) { :block }).to eq [["Main"], {within: 1}, :block]
  end

  it "waits in wait_for_path_to_be until the path matches" do
    helpers = Class.new {
      include Avo::PrefixedTestHelpers

      attr_reader :path_checks

      def current_path
        @path_checks = path_checks.to_i + 1
        (path_checks < 3) ? "/loading" : "/done"
      end
    }.new

    expect { helpers.avo_wait_for_path_to_be(path: "/done", time: 1) }.not_to output(/Timeout::Error/).to_stdout
    expect(helpers.path_checks).to eq 3
  end
end
