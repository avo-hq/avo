module Avo
  module Filters
    class SelectFilter < BaseFilter
      include Searchable

      self.template = "avo/base/select_filter"
    end
  end
end
