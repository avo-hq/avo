require "rails_helper"

RSpec.describe Avo::Engine do
  # Sprockets raises AssetNotPrecompiledError for a stylesheet it was not told to precompile, so a local theme left out
  # of the list broke every Avo page. The dummy app runs Propshaft, hence the stand-in app.
  it "precompiles a local theme's stylesheet under Sprockets" do
    Dir.mktmpdir do |root|
      root = Pathname(root)
      root.join("app/assets/stylesheets/avo/themes").mkpath
      root.join("app/assets/stylesheets/avo/themes/ocean.css").write("")
      app = Struct.new(:root, :config).new(root, ActiveSupport::OrderedOptions.new)
      app.config.assets = ActiveSupport::OrderedOptions.new
      app.config.assets.paths = []
      app.config.assets.precompile = []
      stub_const("Sprockets", Module.new)

      described_class.instance.initializers.find { |initializer| initializer.name == "avo.assets" }.run(app)

      expect(app.config.assets.precompile).to include("avo/themes/ocean.css")
    end
  end
end
