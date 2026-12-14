# What we collect, and the rules for adding a metric, live in one place:
# https://linear.app/avo-hq/document/avo-telemetry-what-we-collect-28974df26d42
class Avo::Services::TelemetryService
  class << self
    def app_name
      Rails.application.class.to_s.split("::").first
    rescue
      nil
    end

    # A stable, anonymous id per install, so HQ can tell apart apps that share
    # a name or have no license key. An HMAC of a fixed label keyed with
    # secret_key_base: one-way, unrelated to Rails' cookie and encryption keys,
    # and, unlike key_generator, independent of the app's hash digest setting,
    # so upgrading load_defaults doesn't change it. Without a secret it falls
    # back to a random id kept in Avo's cache.
    # None from the test environment: without a set secret, Rails writes one into tmp/, which CI starts empty, so every
    # run would count as a new install.
    def install_id
      return if Rails.env.test?

      secret = Rails.application.secret_key_base
      secret.present? ? OpenSSL::HMAC.hexdigest("SHA256", secret, "avo-telemetry-install-id")[0, 32] : cached_install_id
    rescue
      cached_install_id
    end

    def cached_install_id
      Avo.cache_store.fetch("avo.telemetry.install_id") { SecureRandom.hex(16) }
    rescue
      nil
    end

    # The structural counts (resources, fields, field types, actions, filters)
    # are gathered statically with Prism — no boot, no resource instantiation,
    # no user code. The runtime-only values (menus, cache, config) are read
    # here, where the live objects are already on hand.
    def avo_metadata
      structural_metadata.merge(runtime_metadata)
    end

    def structural_metadata
      StaticCollector.new(Rails.root).collect
    rescue => error
      {structural_error: error.class.name}
    end

    def runtime_metadata
      {
        main_menu_present: Avo.configuration.main_menu.present?,
        profile_menu_present: Avo.configuration.profile_menu.present?,
        cache_store: Avo.cache_store&.class&.to_s,
        cache_operational: cache_operational?,
        plugins: plugins_metadata,
        addons: addons_metadata,
        **config_metadata
      }
    end

    # The Avo ecosystem gems actually registered with the plugin manager (a
    # subset of installed gems — only those that booted), with their resolved
    # gem name and version.
    def plugins_metadata
      Avo.plugin_manager.all.map do |plugin|
        {
          name: plugin.gem_name || plugin.name.to_s,
          version: plugin.version
        }
      end
    rescue
      []
    end

    # How the app configured each add-on, from the plugin's own `collect_telemetry`, so core names no add-on.
    # A plugin whose block raises is left out rather than taking the others with it.
    def addons_metadata
      Avo.plugin_manager.all.each_with_object({}) do |plugin, addons|
        values = plugin.telemetry
        addons[plugin.gem_name || plugin.name.to_s] = values if values.present?
      rescue
        next
      end
    rescue
      {}
    end

    # Only the exception class leaves the app: cache client messages carry hosts,
    # ports and connection URLs.
    def cache_operational?
      Avo.cache_store.write("avo-test-cache", "test_value")
      Avo.cache_store.read("avo-test-cache") == "test_value"
    rescue => error
      "error: #{error.class.name}"
    ensure
      begin
        Avo.cache_store.delete("avo-test-cache")
      rescue
        nil
      end
    end

    def config_metadata
      {
        config: {
          root_path: Avo.configuration.root_path
        }
      }
    end
  end
end
