require "rails_helper"

RSpec.describe Avo::Resources::Base do
  # Ruby warns once a class's instances take 8 instance variable layouts ("reached 8 shape variations").
  it "keeps one instance variable layout, however a resource is built and whichever memos run first" do
    on_show = Avo::Resources::Post.new(record: create(:post), view: :show, user: create(:user))
    on_show.record_param
    on_show.get_actions

    on_index = Avo::Resources::Post.new(params: {page: 2})
    on_index.get_filters
    on_index.hydrate(view: :index)

    expect(on_show.instance_variables).to eq on_index.instance_variables
  end

  it "fills a form's fields at a cost per field that does not grow with the number of fields" do
    allocations_per_field = [50, 400].map do |size|
      names = Array.new(size) { |i| :"field_#{i}" }
      resource_class = Class.new(Avo::BaseResource) { define_method(:fields) { names.each { |name| field name, as: :text } } }
      resource_class.abstract_resource!
      record = Struct.new(*names).new
      params = names.to_h { |name| [name.to_s, "value"] }.with_indifferent_access
      resource = resource_class.new(record:, view: :edit)
      resource.detect_fields
      resource.fill_record(record, params)

      allocated = GC.stat(:total_allocated_objects)
      resource.fill_record(record, params)
      expect(record.to_a.uniq).to eq ["value"]
      (GC.stat(:total_allocated_objects) - allocated) / size.to_f
    end

    expect(allocations_per_field.last).to be < allocations_per_field.first * 1.5
  end
end
