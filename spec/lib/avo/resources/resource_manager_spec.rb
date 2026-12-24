require "rails_helper"
require "open3"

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

  describe ".fetch_resources" do
    # Runs a host app in its own process: the dummy app has reloading off in test, and in development its
    # AVO_IN_DEVELOPMENT reload boots Avo early, which hid a stale resource list in the routes.
    it "lists and routes resources added or removed by a code reload, without a scan on every request" do
      script = <<~RUBY
        require "bundler/setup"
        require "rails"
        require "active_record/railtie"
        require "action_controller/railtie"
        require "action_view/railtie"
        require "avo"
        require "json"
        require "tmpdir"

        ROOT = Dir.mktmpdir
        %w[log config app/avo/resources].each { |dir| FileUtils.mkdir_p(File.join(ROOT, dir)) }
        File.write(File.join(ROOT, "config/routes.rb"), "Rails.application.routes.draw { mount_avo }")
        File.write(File.join(ROOT, "config/database.yml"), "development: {adapter: postgresql, database: unused}")
        resource = ->(name) { File.join(ROOT, "app/avo/resources/\#{name}.rb") }
        File.write(resource.call("alpha"), "class Avo::Resources::Alpha < Avo::BaseResource; end")

        class ReloadingApp < Rails::Application
          config.load_defaults Rails::VERSION::STRING.to_f
          config.root = ROOT
          config.enable_reloading = true
          config.eager_load = false
          config.logger = Logger.new(nil)
          config.secret_key_base = "x" * 64
        end
        ReloadingApp.initialize!

        scans = 0
        Rails.autoloaders.main.singleton_class.prepend(Module.new do
          define_method(:eager_load_namespace) { |mod| scans += 1 if mod == Avo::Resources; super(mod) }
        end)
        state = lambda do
          routed = Avo::Engine.routes.routes.filter_map { _1.path.spec.to_s[%r{^/resources/(\\w+)\\(}, 1] }.uniq.sort
          scans = 0
          listed = 3.times.map { Avo::Resources::ResourceManager.fetch_resources.map(&:to_s).sort }.last
          {routed:, listed:, scans:}
        end

        states = [state.call]
        File.write(resource.call("bravo"), "class Avo::Resources::Bravo < Avo::BaseResource; end")
        Rails.application.reloader.reload!
        states << state.call
        File.delete(resource.call("bravo"))
        Rails.application.reloader.reload!
        states << state.call
        puts JSON.generate(states)
      RUBY

      env = {"AVO_IN_DEVELOPMENT" => nil, "RAILS_ENV" => "development"}
      stdout, stderr, status = Open3.capture3(env, RbConfig.ruby, "-e", script, chdir: Avo::Engine.root.to_s)
      expect(status).to be_success, stderr

      alpha = {"routed" => ["alphas"], "listed" => ["Avo::Resources::Alpha"], "scans" => 0}
      with_bravo = {
        "routed" => ["alphas", "bravos"], "listed" => ["Avo::Resources::Alpha", "Avo::Resources::Bravo"], "scans" => 0
      }
      expect(JSON.parse(stdout.lines.last)).to eq([alpha, with_bravo, alpha])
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
