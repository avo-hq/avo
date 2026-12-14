require "rails_helper"

RSpec.describe Avo::Services::TelemetryService do
  describe ".avo_metadata" do
    it "merges static structural counts with the runtime probe" do
      structural = {resources_count: 7, fields_count: 42}
      collector = instance_double(described_class::StaticCollector, collect: structural)
      allow(described_class::StaticCollector).to receive(:new).and_return(collector)

      metadata = described_class.avo_metadata

      # Static structural counts pass through untouched.
      expect(metadata).to include(resources_count: 7, fields_count: 42)
      # Runtime-only values are filled in here.
      expect(metadata).to include(
        :main_menu_present, :profile_menu_present, :cache_store, :cache_operational, :plugins, :addons, :config
      )
      expect(metadata[:config]).to eq(root_path: Avo.configuration.root_path)
    end

    it "collects statically from the app root" do
      expect(described_class::StaticCollector).to receive(:new)
        .with(Rails.root).and_call_original

      described_class.avo_metadata
    end

    it "produces real structural counts from the dummy app" do
      metadata = described_class.avo_metadata

      expect(metadata[:resources_count]).to be > 0
      expect(metadata[:field_types]).to be_a(Hash)
      expect(metadata[:cache_operational]).to be(true).or be_a(String)
    end
  end

  describe ".install_id" do
    it "is nil in the test environment, where CI gives every run a new secret" do
      expect(described_class.install_id).to be_nil
    end

    context "outside the test environment" do
      before { allow(Rails).to receive(:env).and_return(ActiveSupport::EnvironmentInquirer.new("production")) }

      it "is a stable 32-character hex id" do
        id = described_class.install_id

        expect(id).to match(/\A\h{32}\z/)
        expect(described_class.install_id).to eq(id)
      end

      it "changes with the app's secret and contains none of it" do
        app_id = described_class.install_id
        secret = "a1b2c3d4" * 16
        allow(Rails.application).to receive(:secret_key_base).and_return(secret)

        other_id = described_class.install_id

        expect(other_id).to match(/\A\h{32}\z/)
        expect(other_id).not_to eq(app_id)
        expect(secret).not_to include(other_id)
      end

      it "survives a change of the app's key generator digest (load_defaults upgrades)" do
        app_id = described_class.install_id
        allow(ActiveSupport::KeyGenerator).to receive(:hash_digest_class).and_return(OpenSSL::Digest::SHA1)
        allow(Rails.application).to receive(:key_generator)
          .and_return(ActiveSupport::KeyGenerator.new(Rails.application.secret_key_base, hash_digest_class: OpenSSL::Digest::SHA1))

        expect(described_class.install_id).to eq(app_id)
      end

      context "when the app has no secret_key_base" do
        let(:cache) { ActiveSupport::Cache::MemoryStore.new }

        before do
          allow(Rails.application).to receive(:secret_key_base).and_raise(ArgumentError, "Missing secret_key_base")
          allow(Avo).to receive(:cache_store).and_return(cache)
        end

        it "falls back to a random id that it keeps in Avo's cache" do
          id = described_class.install_id

          expect(id).to match(/\A\h{32}\z/)
          expect(described_class.install_id).to eq(id)
        end

        it "returns nil when the cache fails too" do
          allow(cache).to receive(:fetch).and_raise(Errno::ECONNREFUSED)

          expect(described_class.install_id).to be_nil
        end
      end
    end
  end

  describe ".cache_operational?" do
    let(:cache) { ActiveSupport::Cache::MemoryStore.new }
    let(:connection_error) { "Error connecting to Redis on 10.0.4.12:6379" }

    before { allow(Avo).to receive(:cache_store).and_return(cache) }

    it "returns true for a working cache and leaves no test key behind" do
      expect(described_class.cache_operational?).to be(true)
      expect(cache.exist?("avo-test-cache")).to be(false)
    end

    it "reports only the exception class when write raises" do
      allow(cache).to receive(:write).and_raise(Errno::ECONNREFUSED, connection_error)

      result = described_class.cache_operational?

      expect(result).to eq("error: Errno::ECONNREFUSED")
      expect(result).not_to include("10.0.4.12")
      expect(result).not_to include("6379")
    end

    it "deletes the test key when read raises after a successful write" do
      allow(cache).to receive(:read).and_raise(RuntimeError, connection_error)

      expect(described_class.cache_operational?).to eq("error: RuntimeError")
      expect(cache.exist?("avo-test-cache")).to be(false)
    end

    it "does not raise when the cleanup delete raises" do
      allow(cache).to receive(:delete).and_raise(RuntimeError, connection_error)

      expect(described_class.cache_operational?).to be(true)
    end
  end

  describe ".addons_metadata" do
    def plugin(gem_name, &telemetry)
      Avo::Plugin.new(name: gem_name, priority: 10).tap do |plugin|
        allow(plugin).to receive(:gem_name).and_return(gem_name)
        plugin.collect_telemetry(&telemetry) if telemetry
      end
    end

    it "reports what each add-on collects, read when the report is built, under its gem name" do
      setting = false
      plugins = [plugin("avo-dynamic_filters") { {simple_filters: setting} }, plugin("avo-kanban")]
      allow(Avo.plugin_manager).to receive(:all).and_return(plugins)
      setting = true

      expect(described_class.avo_metadata[:addons]).to eq("avo-dynamic_filters" => {simple_filters: true})
    end

    it "leaves out an add-on whose block raises, and keeps the others" do
      plugins = [plugin("avo-broken") { raise "boom" }, plugin("avo-scopes") { {used: true} }]
      allow(Avo.plugin_manager).to receive(:all).and_return(plugins)

      expect(described_class.addons_metadata).to eq("avo-scopes" => {used: true})
    end
  end

  describe ".plugins_metadata" do
    def plugin_double(gem_name:, name:, version:)
      instance_double(Avo::Plugin, gem_name: gem_name, name: name, version: version)
    end

    it "maps registered plugins to their resolved gem name and version" do
      plugin = plugin_double(gem_name: "avo-kanban", name: "avo-kanban", version: "4.0.0")
      allow(Avo.plugin_manager).to receive(:all).and_return([plugin])

      expect(described_class.plugins_metadata).to eq([{name: "avo-kanban", version: "4.0.0"}])
    end

    it "falls back to the registration name when the gem can't be resolved" do
      plugin = plugin_double(gem_name: nil, name: :rhino, version: nil)
      allow(Avo.plugin_manager).to receive(:all).and_return([plugin])

      expect(described_class.plugins_metadata).to eq([{name: "rhino", version: nil}])
    end

    it "returns an empty array when the plugin manager raises" do
      allow(Avo.plugin_manager).to receive(:all).and_raise("boom")

      expect(described_class.plugins_metadata).to eq([])
    end
  end
end
