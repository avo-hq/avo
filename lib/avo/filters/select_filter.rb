module Avo
  module Filters
    class SelectFilter < BaseFilter
      include Avo::Concerns::SearchableFilter

      self.template = "avo/base/select_filter"
    end
  end
end
