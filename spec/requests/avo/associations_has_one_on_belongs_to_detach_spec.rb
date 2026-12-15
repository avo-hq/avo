# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Associations detach a belongs_to shown as has_one", type: :request do
  let(:admin_user) { create :user, roles: {admin: true} }
  let(:author) { create :user }
  let(:post_record) { create :post, user: author }

  before do
    login_as admin_user, scope: :user

    Avo::Resources::Post.with_temporary_items do
      field :name, as: :text
      field :user, as: :has_one
    end
  end

  after { Avo::Resources::Post.restore_items_from_backup }

  it "clears the foreign key" do
    delete "/admin/resources/posts/#{post_record.to_param}/user/#{author.to_param}", as: :turbo_stream

    expect(post_record.reload.user_id).to be_nil
  end
end
