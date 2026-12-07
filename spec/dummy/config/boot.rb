# Set up gems listed in the Gemfile.
ENV["BUNDLE_GEMFILE"] ||= File.expand_path("../../../Gemfile", __dir__)

ENV["AVO_IN_DEVELOPMENT"] = "1"

ENV["SECRET_KEY_BASE"] = "130b8d0a74b5b73bfb2d0505c3de8250"

require "bundler/setup" if File.exist?(ENV["BUNDLE_GEMFILE"])
# ActiveSupport 6.1 uses Logger before requiring it, and concurrent-ruby stopped loading it in 1.3.5.
require "logger"
require "bootsnap/setup" unless ENV["CI"] # Speed up boot time by caching expensive operations.
$LOAD_PATH.unshift File.expand_path("../../../lib", __dir__)
