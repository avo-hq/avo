module Avo
  module Fields
    module Concerns
      module IsDisabled
        extend ActiveSupport::Concern

        attr_reader :disabled

        def is_disabled?
          # A save reads the block as the form it submits, so a create skips a field only the New form disables
          Avo::ExecutionContext.new(target: disabled, record: record, view: view.submitted_form, resource: resource).handle
        end
      end
    end
  end
end
