require "rails_helper"

RSpec.describe "Writing form params", type: :request do
  let(:admin_user) { create :user, roles: {admin: true} }

  before { login_as admin_user }

  after { Avo::Resources::Comment.restore_items_from_backup }

  describe "a field its form disables" do
    # This suite raises on a param strong params refuse. An app drops the param and saves the rest.
    around do |example|
      ActionController::Parameters.action_on_unpermitted_parameters = :log
      example.run
    ensure
      ActionController::Parameters.action_on_unpermitted_parameters = :raise
    end

    it "is not written on create when only the New form disables it" do
      Avo::Resources::Comment.with_temporary_items do
        field :body, as: :textarea
        field :posted_at, as: :date_time, disabled: -> { view == :new }
      end

      post "/admin/resources/comments", params: {comment: {body: "first", posted_at: "2026-01-01T10:00:00Z"}}

      expect(Comment.find_by!(body: "first").posted_at).to be_nil
    end

    it "is not written on update when only the Edit form disables it" do
      Avo::Resources::Comment.with_temporary_items do
        field :body, as: :textarea, disabled: -> { view == :edit }
      end
      comment = create :comment, body: "original"

      put "/admin/resources/comments/#{comment.to_param}", params: {comment: {body: "tampered"}}

      expect(comment.reload.body).to eq "original"
    end

    it "is not written on create when the resource declares it disabled for the New form" do
      Avo::Resources::Comment.with_temporary_items do
        field :body, as: :textarea
        field :posted_at, as: :date_time, disabled: view.new?
      end

      post "/admin/resources/comments", params: {comment: {body: "first", posted_at: "2026-01-01T10:00:00Z"}}

      expect(Comment.find_by!(body: "first").posted_at).to be_nil
    end

    it "is not written on update when the resource declares it disabled for the Edit form" do
      Avo::Resources::Comment.with_temporary_items do
        field :body, as: :textarea, disabled: view.edit?
      end
      comment = create :comment, body: "original"

      put "/admin/resources/comments/#{comment.to_param}", params: {comment: {body: "tampered"}}

      expect(comment.reload.body).to eq "original"
    end

    it "is not written on create when the request names a view the field is enabled on" do
      Avo::Resources::Comment.with_temporary_items do
        field :body, as: :textarea
        field :posted_at, as: :date_time, disabled: -> { view.form? }
      end

      post "/admin/resources/comments?view=show", params: {comment: {body: "first", posted_at: "2026-01-01T10:00:00Z"}}

      expect(Comment.find_by!(body: "first").posted_at).to be_nil
    end

    it "is not written on update when the request names a view the resource declares it enabled for" do
      Avo::Resources::Comment.with_temporary_items do
        field :body, as: :textarea, disabled: view.form?
      end
      comment = create :comment, body: "original"

      put "/admin/resources/comments/#{comment.to_param}?view=show", params: {comment: {body: "tampered"}}

      expect(comment.reload.body).to eq "original"
    end
  end

  it "skips an attach field the attach form disables" do
    Avo::Resources::Team.with_temporary_items do
      field :team_members, as: :has_many, through: :memberships, attach_fields: -> {
        field :level, as: :text, disabled: -> { view.new? && resource.present? }
      }
    end
    team = create :team
    member = create :user

    get "/admin/resources/teams/#{team.to_param}/team_members/new"
    expect(Capybara.string(response.body)).to have_css("input[name='fields[level]'][disabled]")

    post "/admin/resources/teams/#{team.to_param}/team_members", params: {fields: {related_id: member.to_param, level: "admin"}, view: "show"}, as: :turbo_stream

    expect(team.memberships.to_a).to contain_exactly(have_attributes(user: member, level: nil))
  ensure
    Avo::Resources::Team.restore_items_from_backup
  end

  it "saves an attach field the attach form shows, whatever its visible: block answers" do
    Avo::Resources::Team.with_temporary_items do
      field :team_members, as: :has_many, through: :memberships, attach_fields: -> { field :level, as: :text, visible: -> { false } }
    end
    team = create :team
    member = create :user

    get "/admin/resources/teams/#{team.to_param}/team_members/new"
    expect(Capybara.string(response.body)).to have_field("fields[level]")

    post "/admin/resources/teams/#{team.to_param}/team_members", params: {fields: {related_id: member.to_param, level: "admin"}, view: "show"}, as: :turbo_stream

    expect(team.memberships.to_a).to contain_exactly(have_attributes(user: member, level: "admin"))
  ensure
    Avo::Resources::Team.restore_items_from_backup
  end

  it "attaches a record through a panel the parent declares for the page the request names" do
    Avo::Resources::User.with_temporary_items do
      field :posts, as: :has_many if view.show?
    end
    user = create :user
    post_record = create :post

    post "/admin/resources/users/#{user.to_param}/posts", params: {fields: {related_id: post_record.to_param}, view: "show"}, as: :turbo_stream

    expect(user.reload.posts).to include post_record
  ensure
    Avo::Resources::User.restore_items_from_backup
  end

  it "leaves the parent's own columns alone when an attach names the New form" do
    Avo::Resources::User.with_temporary_items do
      field :custom_css, as: :textarea, default: "from the default"
      field :fish, as: :has_one
    end
    user = create :user, custom_css: nil
    fish = create :fish

    post "/admin/resources/users/#{user.to_param}/fish", params: {fields: {related_id: fish.to_param}, view: "new"}, as: :turbo_stream

    expect(user.reload.fish).to eq fish
    expect(user.custom_css).to be_nil
  ensure
    Avo::Resources::User.restore_items_from_backup
  end
end
