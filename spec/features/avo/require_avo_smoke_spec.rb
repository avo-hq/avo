require "spec_helper"
require "open3"
require "pathname"
require "rbconfig"

RSpec.describe "require avo smoke test" do
  it "loads avo with bundler setup and exits successfully" do
    root = Pathname.new(__dir__).join("..", "..", "..").expand_path
    script = <<~RUBY
      require "bundler/setup"
      require "avo"
      puts "OK"
    RUBY

    stdout, stderr, status = Open3.capture3(RbConfig.ruby, "-e", script, chdir: root.to_s)

    expect(status.success?).to eq(true), "stdout: #{stdout}\nstderr: #{stderr}"
    expect(stdout).to include("OK")
  end

  # `rails new --minimal` skips Active Job, which is what usually loads ActiveSupport's
  # duration helpers (`1.hour`) and lets engines eager load job classes.
  it "boots and eager loads in a rails new --minimal app" do
    root = Pathname.new(__dir__).join("..", "..", "..").expand_path
    script = <<~RUBY
      require "bundler/setup"
      require "rails"
      require "active_model/railtie"
      require "active_record/railtie"
      require "action_controller/railtie"
      require "action_view/railtie"
      require "avo"
      require "tmpdir"

      class MinimalApp < Rails::Application
        config.load_defaults Rails::VERSION::STRING.to_f
        config.eager_load = true
        config.logger = Logger.new(nil)
        config.secret_key_base = "x" * 64
        config.root = Dir.mktmpdir.tap { |dir| Dir.mkdir(File.join(dir, "log")) }
      end

      MinimalApp.initialize!
      abort "Active Job got loaded, so this no longer checks a minimal app" if defined?(ActiveJob)
      puts "OK"
    RUBY

    stdout, stderr, status = Open3.capture3(RbConfig.ruby, "-e", script, chdir: root.to_s)

    expect(status.success?).to eq(true), "stdout: #{stdout}\nstderr: #{stderr}"
    expect(stdout).to include("OK")
  end
end
