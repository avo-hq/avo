require "rails_helper"

RSpec.describe Avo::Fields::HasOneField, type: :model do
  before { Avo::Current.resource_manager = Avo::Resources::ResourceManager.build }

  it "finds the association by the field's id, not by its label" do
    user = create :user
    post = create :post

    described_class.new(:post, name: "Main article").fill_field(user, "post", post.to_param, {})

    expect(user.post).to eq post
  end
end
