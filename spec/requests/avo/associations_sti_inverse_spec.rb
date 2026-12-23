# frozen_string_literal: true

require "rails_helper"

# In development, a direct has_many or has_one on an STI model raises without an inverse, to ask for `inverse_of`.
RSpec.describe "Association panels on an STI model, in development", type: :request do
  let(:admin_user) { create :user, roles: {admin: true} }
  let(:sibling) { Sibling.create!(name: "Sam", user: admin_user) }

  before do
    login_as admin_user, scope: :user
    # The stub puts a singleton on Rails.env, and 3.x marshals it into Avo.cache_store; a double does not.
    cache_store = instance_double(ActiveSupport::Cache::Store, read: nil, exist?: false, write: true, delete: true)
    allow(Avo).to receive(:cache_store).and_return(cache_store)
    allow(Rails.env).to receive(:development?).and_return(true)
  end

  # Gives a model an association the dummy app lacks, for one example.
  def with_association(model, macro, name, **)
    reflections = model._reflections
    model.public_send(macro, name, **)
    yield
  ensure
    model._reflections = reflections
    model.clear_reflections_cache
  end

  def show_panel(field_id, **field_options)
    allow_any_instance_of(Avo::Resources::Sibling).to receive(:fields) { |resource| resource.field field_id, **field_options }
  end

  it "loads a has_many :through panel, which Avo links without an inverse" do
    show_panel :user_comments, as: :has_many, use_resource: Avo::Resources::Comment

    with_association(Sibling, :has_many, :user_comments, through: :user, source: :comments) do
      expect(Sibling.reflect_on_association(:user_comments).inverse_of).to be_nil

      get "/admin/resources/siblings/#{sibling.id}/user_comments?turbo_frame=has_many_field_show_user_comments"

      expect(response).to have_http_status :ok
    end
  end

  it "loads a has_one field that shows a belongs_to, where the parent holds the key" do
    show_panel :owner, as: :has_one

    with_association(Sibling, :belongs_to, :owner, class_name: "User", foreign_key: :user_id, optional: true) do
      expect(Sibling.reflect_on_association(:owner).inverse_of).to be_nil

      get "/admin/resources/siblings/#{sibling.id}/owner/#{admin_user.to_param}?turbo_frame=has_one_field_show_owner"

      expect(response).to have_http_status :ok
    end
  end

  it "still asks for inverse_of on a has_many over a foreign key" do
    show_panel :spouses, as: :has_many

    expect {
      get "/admin/resources/siblings/#{sibling.id}/spouses?turbo_frame=has_many_field_show_spouses"
    }.to raise_error(RuntimeError, /Please configure the 'inverse_of' option for the 'has_many :spouses'/)
  end
end
