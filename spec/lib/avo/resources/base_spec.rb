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
end
