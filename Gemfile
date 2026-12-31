source "https://rubygems.org"
git_source(:github) { |repo| "https://github.com/#{repo}.git" }

# Declare your gem's dependencies in avo.gemspec.
# Bundler will treat runtime dependencies like base dependencies, and
# development dependencies will be added by default to the :development group.
gemspec

# =============================================================================
# RAILS & CORE DEPENDENCIES
# =============================================================================
gem "rails", ">= 8.1.0"
# gem "rails", github: "rails/rails", branch: "main"

# ActiveStorage for file uploads
gem "activestorage", ">= 8.1.0"

# Asset pipeline
gem "jsbundling-rails"
gem "cssbundling-rails"
gem "propshaft"

# =============================================================================
# DATABASE & ORM
# =============================================================================
gem "pg", ">= 0.18", "< 2.0"

# =============================================================================
# SERVER & DEPLOYMENT
# =============================================================================
gem "puma", "~> 8.0"
gem "bootsnap", ">= 1.4.2", require: false
gem "redis", "~> 5.0"

# =============================================================================
# AUTHENTICATION & AUTHORIZATION
# =============================================================================
gem "devise"

# =============================================================================
# SEARCH & FILTERING
# =============================================================================
gem "ransack", ">= 4.2.0"

# =============================================================================
# UI & FRONTEND
# =============================================================================
gem "active_link_to"
gem "meta-tags"
gem "friendly_id", "~> 5.5.1"

# =============================================================================
# DATA & ANALYTICS
# =============================================================================
gem "groupdate"
gem "hightop"
gem "active_median"
gem "chartkick"
gem "mapkick-rb", "~> 0.1.4"
gem "mapkick-static"

# =============================================================================
# UTILITIES & HELPERS
# =============================================================================
gem "zeitwerk"
gem "iso"
gem "addressable"
gem "acts_as_list"
gem "acts-as-taggable-on", ">= 12.0"
gem "bundler-integrity", "~> 1.0"
gem "countries"
gem "image_processing", "~> 2.0"
# image_processing 2 no longer depends on these; it loads the one `variant_processor` names when a variant is made.
gem "mini_magick", require: false
gem "ruby-vips", require: false
gem "prefixed_ids"
gem "hashid-rails", "~> 1.4", ">= 1.4.1"
gem "money-rails", "~> 1.12"
gem "csv"
gem "view_component", ">= 4.9.0"
# pagy 43.9 needs Ruby 3.4 and Depfu locks it for Ruby 3.3 anyway. Appraisals lifts the cap for Ruby 3.4.
gem "pagy", "< 43.9"

# =============================================================================
# AWS & CLOUD SERVICES
# =============================================================================
gem "aws-sdk-s3", require: false
gem "net-smtp", require: false

# =============================================================================
# AVO EXTENSIONS
# =============================================================================
gem "avo-money_field"
gem "avo-record_link_field"
gem "avo-lexxy_field"
gem "avo-rhino_field"
gem "marksmith"
gem "commonmarker"
gem "pluggy", path: "./pluggy"

# =============================================================================
# DEVELOPMENT
# =============================================================================
group :development do
  # Code quality & linting
  gem "standard", require: false
  gem "rubocop", require: false
  gem "rubocop-shopify", require: false
  gem "rubycritic", require: false

  # Release helpers
  gem "bump", require: false
  gem "gem-release", require: false

  # Documentation & annotations
  gem "annotate"
  gem "ripper-tags", require: false

  # Development tools
  gem "htmlbeautifier"
  gem "hotwire-livereload", "~> 1.3.0"
  gem "actual_db_schema"

  # Performance profiling
  gem "derailed_benchmarks", "~> 2.1", ">= 2.1.2"
  gem "ruby-statistics", "< 4"  # Keep version locked until derailed_benchmarks PR gets merged

  # Development console & debugging
  gem "web-console", ">= 3.3.0"
  # Required by lookbook for livereload
  gem "listen", ">= 3.5.1"
  gem "actioncable"
  gem "debug", platforms: [:mri, :windows]

  gem "ruby-lsp-rspec", require: false

  # Uncomment for performance profiling
  # gem "rack-mini-profiler"
  # gem "memory_profiler"
  # gem "stackprof"
  # gem "ruby-prof"
  # gem "pry-rails"
end

# =============================================================================
# TEST
# =============================================================================
group :test do
  # RSpec & testing framework
  gem "rspec-rails", "~> 6.0", ">= 6.0.3"
  gem "rspec-retry", "~> 0.6.2"
  gem "rails-controller-testing"
  gem "parallel_tests"

  # Browser testing
  gem "capybara"
  gem "cuprite"

  # Test utilities
  gem "fuubar"
  gem "webmock"
  gem "launchy", require: false
  gem "spring"
  gem "spring-commands-rspec"

  # Coverage reporting
  # simplecov 1.4 needs Ruby 3.4 and Depfu locks it for Ruby 3.3 anyway
  gem "simplecov", "< 1.4", require: false
  gem "simplecov-cobertura"
  gem "simplecov-lcov"

  # Performance testing
  gem "test-prof"
  gem "database_cleaner-active_record"

  # A11y
  gem "selenium-webdriver"
  gem "axe-core-rspec"
  gem "axe-core-capybara"
end

# =============================================================================
# DEVELOPMENT & TEST
# =============================================================================
group :development, :test do
  # Debugging & console
  gem "amazing_print"
  gem "dotenv-rails"

  # CI automation & code review
  gem "danger", require: false
  # git 6 removed Git::Base, which danger 9.6.1 still loads: https://github.com/danger/danger/issues/1560
  gem "git", "< 6", require: false

  # Test data & factories
  gem "faker", require: false
  gem "factory_bot_rails"

  # Code quality & linting
  gem "i18n-tasks", ">= 1.0.12"
  gem "erb-formatter", require: false
  gem "erb_lint", require: false

  # Language server & IDE support
  gem "solargraph", require: false
  gem "solargraph-rails", require: false

  # AI & external services
  gem "ruby-openai"

  # Build & dependency management
  gem "appraisal", require: false

  gem "openssl"

  # Component documentation & preview
  gem "lookbook", ">= 2.3.8"
end

# =============================================================================
# PLATFORM SPECIFIC
# =============================================================================
# Windows does not include zoneinfo files, so bundle the tzinfo-data gem
gem "tzinfo-data", platforms: [:windows, :jruby]
