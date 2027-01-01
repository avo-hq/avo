module Avo
  # Pass the class itself, e.g. `format_using: Initials`. Define an instance
  # method `def call` using the same `value`, `record` and helpers as a block.
  class Callable
    def self.call(execution_context)
      new(execution_context).call
    end

    def self.to_proc
      callable = self
      -> { callable.call(self) }
    end

    def initialize(execution_context)
      @execution_context = execution_context
    end

    delegate_missing_to :@execution_context
  end
end
