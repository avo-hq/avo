["3.3", "3.4"].each do |ruby_version|
  ["7.1", "8.0", "8.1"].each do |rails_version|
    appraise "rails-#{rails_version}-ruby-#{ruby_version}" do
      gem "psych", "< 4"
      # The trailing .0 holds the minor: "~> 8.0" admits 8.1, and Depfu takes it
      gem "rails", "~> #{rails_version}.0"
      gem "activestorage", "~> #{rails_version}.0"
      gem "acts-as-taggable-on"
      # ActiveSupport before 7.2.4, and every 8.0 release, passes `quirks_mode:` to JSON.generate, which json 3 rejects
      gem "json", "< 3" if ["7.1", "8.0"].include?(rails_version)
      # The Gemfile caps pagy at its last Ruby 3.3 release
      gem "pagy" unless ruby_version == "3.3"

      # lexxy requires rails >= 8.0.2
      remove_gem "avo-lexxy_field" if rails_version == "7.1"

      # Rails 7.1 keeps view_component 3 under test. Rails 8 takes the Gemfile's requirement, so CI runs 4 as well.
      gem "view_component", "3.27.0" if rails_version == "7.1"
    end
  end
end
