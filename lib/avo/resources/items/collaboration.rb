class Avo::Resources::Items::Collaboration
  prepend Avo::Concerns::IsResourceItem

  include Avo::Concerns::HasItemType
  include Avo::Concerns::IsVisible
  include Avo::Concerns::VisibleInDifferentViews

  def initialize(**args)
    args.each do |key, value|
      instance_variable_set(:"@#{key}", value)
    end

    # The timeline renders only for a saved record, so on the new record form it would leave an empty sidebar column.
    @show_on_new = false

    post_initialize if respond_to?(:post_initialize)
  end
end
