require_relative "named_base_generator"

module Generators
  module Avo
    class ScopeGenerator < NamedBaseGenerator
      source_root File.expand_path("templates", __dir__)

      namespace "avo:scope"
      desc <<~DESC
        Description:
            Generate an Avo scope in app/avo/scopes.

        Docs:
            https://docs.avohq.io/4.0/scopes.html
      DESC

      def create
        template "scope.tt", "app/avo/scopes/#{singular_name}.rb"
      end
    end
  end
end
