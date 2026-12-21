require "rails_helper"

# Ruby warns once a class's instances take 8 instance variable layouts ("reached 8 shape variations").
RSpec.describe "Instance variable layout", type: :request do
  let(:user) { create(:user) }
  let(:post_record) { create(:post, user:) }

  it "keeps one layout per field class, whichever memos run first and whatever hydrate sets" do
    {
      Avo::Fields::TextField => :name,
      Avo::Fields::BelongsToField => :user
    }.each do |field_class, id|
      on_show = field_class.new(id)
      on_show.table_header_label
      on_show.type

      on_index = field_class.new(id).hydrate(resource: Avo::Resources::Post.new, record: post_record, user:)
      on_index.type
      on_index.attribute_id
      on_index.table_header_label
      on_index.foreign_key if on_index.respond_to?(:foreign_key)

      expect(on_show.instance_variables).to eq(on_index.instance_variables), "#{field_class} instance_variables differ"
    end
  end

  it "keeps one layout per resource class, however a resource is built and whichever memos run first" do
    on_show = Avo::Resources::Post.new(record: post_record, view: :show, user:)
    on_show.record_param
    on_show.get_actions

    on_index = Avo::Resources::Post.new(params: {page: 2})
    on_index.get_filters
    on_index.hydrate(view: :index)

    expect(on_show.instance_variables).to eq(on_index.instance_variables), "resource instance_variables differ"
  end
end
