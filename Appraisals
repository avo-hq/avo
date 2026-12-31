["3.3", "3.4"].each do |ruby_version|
  ["7.1", "8.0"].each do |rails_version|
    appraise "rails-#{rails_version}-ruby-#{ruby_version}" do
      gem "psych", "< 4"
      gem "rails", "~> #{rails_version}"
      gem "activestorage", "~> #{rails_version}"
      gem "acts-as-taggable-on"
      # ActiveSupport before 7.2.4, and every 8.0 release, passes `quirks_mode:` to JSON.generate, which json 3 rejects
      gem "json", "< 3"
      # The Gemfile caps pagy at its last Ruby 3.3 release
      gem "pagy" unless ruby_version == "3.3"

      # lexxy requires rails >= 8.0.2
      remove_gem "avo-lexxy_field" if rails_version == "7.1"

      if rails_version == "8.0" && ruby_version == "3.3.0"
        gem "view_component", "4.0.0"
      else
        gem "view_component", "3.27.0"
      end
    end
  end
end
