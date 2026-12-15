require_relative "named_base_generator"

module Generators
  module Avo
    class FilterGenerator < NamedBaseGenerator
      source_root File.expand_path("templates", __dir__)

      class_option :type, type: :string, default: "boolean"

      namespace "avo:filter"
      desc <<~DESC
        Description:
            Generate an Avo filter in app/avo/filters. Pick its kind with --type: boolean, select, text, multiple_select, or date_time.

        Docs:
            https://docs.avohq.io/4.0/basic-filters.html
      DESC

      def create_resource_file
        raise "Invalid filter type '#{options[:type]}'" unless filter_types.include? options[:type]

        template "filters/#{options[:type]}_filter.tt", "app/avo/filters/#{singular_name}.rb"
      end

      private

      def filter_types
        %w[boolean select text multiple_select date_time]
      end
    end
  end
end
