# frozen_string_literal: true

module Avo
  module Services
    class URIService
      LINK_SCHEMES = %w[http https mailto tel].freeze unless defined?(LINK_SCHEMES)

      class << self
        def parse(path)
          new path
        end

        # A url built from record data can carry a javascript: scheme, which runs when an admin clicks the link, so
        # the text before the first colon must be a scheme we know. Matched as bytes: a regex raises on invalid UTF-8.
        def linkable(url)
          return url unless url.is_a?(String)

          scheme = url.b[/\A([^:\/?#]+):/, 1]
          url if scheme.nil? || LINK_SCHEMES.include?(scheme.downcase)
        end
      end

      attr_reader :uri

      def initialize(path = "")
        @uri = Addressable::URI.parse(path)
      end

      def call
        to_s
      end

      def append_paths(*paths)
        paths = Array.wrap(paths).flatten

        return self if paths.blank?

        # Add the intermediary forward slash
        @uri.path.concat("/") unless @uri.path.ends_with? "/"

        # Add the paths to the URI
        @uri.path = @uri.path.concat(join_paths(paths))

        self
      end
      alias_method :append_path, :append_paths

      def append_query(params)
        params = if params.is_a? Hash
          # Escape each pair so values with `&`, `+`, spaces or nested hashes survive the round trip
          params.map do |key, value|
            value.to_query(key)
          end
        else
          {}
        end

        return self if params.blank?

        # Add the query params to the URI
        @uri.query = [@uri.query, *params].compact.join("&")

        self
      end

      def to_s
        @uri.to_s
      end

      private

      def join_paths(paths)
        paths
          .map do |path|
            sanitize_path path
          end
          .join("/")
      end

      # Removes the forward slash if it's present at the start of the path
      def sanitize_path(path)
        path = path[1..] if path.to_s.starts_with? "/"

        ERB::Util.url_encode path
      end
    end
  end
end
