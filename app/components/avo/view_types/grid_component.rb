# frozen_string_literal: true

class Avo::ViewTypes::GridComponent < Avo::ViewTypes::BaseViewTypeComponent
  def self.refreshable? = true

  # Resolved once per request for every card's cache key. The index resource is the same class as each row's, so a
  # per-resource `cache_context` override is honored.
  def cache_context
    @cache_context ||= @resource.cache_context
  end
end
