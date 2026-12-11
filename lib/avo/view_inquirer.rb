# Allows to check the the view type by using `view.index?` or `view.edit?` etc...
# It also allows to check if the view is a form or a display view by using `view.form?` or `view.display?`
module Avo
  class ViewInquirer < ActiveSupport::StringInquirer
    DISPLAY_VIEWS = %w[index show].freeze unless defined? DISPLAY_VIEWS
    FORM_VIEWS = %w[new edit create update].freeze unless defined? FORM_VIEWS
    SUBMITTED_FORMS = {"create" => "new", "update" => "edit"}.freeze unless defined? SUBMITTED_FORMS

    def initialize(view)
      super(view.to_s)

      @display = in? DISPLAY_VIEWS
      @form = in? FORM_VIEWS
      @single = in? [*FORM_VIEWS, :show].compact.uniq
    end

    def display?
      @display
    end

    def form?
      @form
    end

    def single?
      @single
    end

    # A create saves the New form and an update the Edit form, so what a form declares can be read on its save
    def submitted_form
      SUBMITTED_FORMS.key?(to_s) ? self.class.new(SUBMITTED_FORMS[to_s]) : self
    end

    # To avoid breaking changes we allow the comparison with symbols
    def ==(other)
      if other.is_a? Symbol
        to_sym == other
      else
        super
      end
    end

    def in?(another_object)
      super(another_object.map(&:to_s))
    end
  end
end
