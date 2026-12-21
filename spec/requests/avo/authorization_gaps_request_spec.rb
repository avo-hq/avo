# frozen_string_literal: true

require "rails_helper"

# AVO-1897: routes that reached a record past the policy the resource's own page asks.
RSpec.describe "Authorization gaps", type: :request do
  let(:admin_user) { create :user, roles: {admin: true} }
  let(:other_user) { create :user }

  before { login_as admin_user, scope: :user }

  # Stands in for a policy client: denies when the block returns true for (action, service, record).
  def deny_when(&denied)
    allow_any_instance_of(Avo::Services::AuthorizationService).to receive(:authorize_action).and_wrap_original do |original, action, *args, **kwargs|
      if denied.call(action.to_s.delete_suffix("?").to_sym, original.receiver, kwargs[:record] || original.receiver.record)
        next false if kwargs[:raise_exception] == false

        raise Avo::NotAuthorizedError
      end

      original.call(action, *args, **kwargs)
    end
  end

  describe "update" do
    let!(:post_record) { create :post, user: other_user, name: "Theirs" }

    # The owner-only policy many hosts write: `record.user == user`.
    before { deny_when { |action, service| action.in?([:edit, :update]) && service.record.try(:user_id) != service.user.id } }

    it "refuses an update that makes the record pass its policy by changing it" do
      put "/admin/resources/posts/#{post_record.to_param}", params: {post: {user_id: admin_user.id, name: "Mine now"}}

      expect(response).to have_http_status :forbidden
      expect(post_record.reload).to have_attributes(user_id: other_user.id, name: "Theirs")
    end

    it "refuses a reactive edit form the same way" do
      put "/admin/resources/posts/#{post_record.to_param}/edit", params: {react_on: "user", post: {user_id: admin_user.id}}

      expect(response).to have_http_status :forbidden
    end

    it "still checks the submitted values" do
      own_post = create :post, user: admin_user, name: "Mine"
      deny_when { |action, service| action == :update && service.record.try(:name) == "Forbidden" }

      put "/admin/resources/posts/#{own_post.to_param}", params: {post: {name: "Forbidden"}}

      expect(own_post.reload.name).to eq "Mine"
    end

    it "updates a record its policy allows" do
      own_post = create :post, user: admin_user, name: "Mine"

      put "/admin/resources/posts/#{own_post.to_param}", params: {post: {name: "Renamed"}}

      expect(own_post.reload.name).to eq "Renamed"
    end
  end

  describe "actions" do
    let(:allowed_post) { create :post, published_at: nil }
    let(:denied_post) { create :post, published_at: nil }

    before { deny_when { |action, _service, record| action == :act_on && record == denied_post } }

    def toggle_published(*posts)
      post "/admin/resources/posts/actions",
        params: {action_id: "Avo::Actions::TogglePublished", fields: {avo_resource_ids: posts.map(&:to_param).join(",")}},
        headers: {"Accept" => "text/vnd.turbo-stream.html"}
    end

    it "refuses a run that includes a record act_on? denies" do
      toggle_published(allowed_post, denied_post)

      expect(response).to have_http_status :forbidden
      expect([allowed_post, denied_post].map { |record| record.reload.published_at }).to eq [nil, nil]
    end

    it "runs on the records act_on? allows" do
      toggle_published(allowed_post)

      expect(allowed_post.reload.published_at).to be_present
    end
  end

  describe "a refusal" do
    # The dummy's home page is the projects index.
    before { deny_when { |action, _service, record| action == :index && record == Project } }

    it "renders 403 when going back would loop to the refused home page" do
      get "/admin/"
      # Not follow_redirect!, which sends the redirecting URL as the Referer. A browser keeps the original (none).
      get response.location

      expect(response).to have_http_status :forbidden
      expect(response.body).to include "You are not authorized to perform this action."
    end

    it "sends the user back to the page they came from" do
      get "/admin/resources/projects", headers: {"Referer" => "http://www.example.com/admin/resources/users"}

      expect(response).to redirect_to "http://www.example.com/admin/resources/users"
    end

    # A fetch keeps DELETE across a 302, so going back would replay it on the page it came from.
    it "sends a refused DELETE back with a GET" do
      post_record = create :post, user: other_user
      deny_when { |action| action == :destroy }

      delete "/admin/resources/posts/#{post_record.to_param}", headers: {"Referer" => "http://www.example.com/admin/resources/users"}

      expect(response).to have_http_status :see_other
    end

    it "renders 403 when the page they came from is the one refused" do
      get "/admin/resources/projects", headers: {"Referer" => "http://www.example.com/admin/resources/projects"}

      expect(response).to have_http_status :forbidden
    end
  end

  # A plugin engine's controllers inherit Avo's but generate URLs against the engine's own routes.
  describe "a refusal inside a plugin engine" do
    before do
      stub_const("Avo::RefusalSpec", Module.new)
      Avo::RefusalSpec.module_eval <<~RUBY, __FILE__, __LINE__ + 1
        class Engine < ::Rails::Engine
          isolate_namespace Avo::RefusalSpec
          routes.draw { get "refusal", to: "refusals#show" }
        end

        class RefusalsController < ::Avo::ApplicationController
          def show = raise(Avo::NotAuthorizedError)
        end
      RUBY

      Rails.application.routes.disable_clear_and_finalize = true
      Rails.application.routes.draw { mount Avo::RefusalSpec::Engine, at: "/refusal_spec" }
    ensure
      Rails.application.routes.disable_clear_and_finalize = false
    end

    after { Rails.application.reload_routes! }

    it "renders 403" do
      get "/refusal_spec/refusal"

      expect(response).to have_http_status :forbidden
    end
  end

  describe "distribution chart" do
    it "refuses a chart of a resource whose index the policy denies" do
      deny_when { |action, _service| action == :index }

      get "/admin/posts/status/distribution_chart"

      expect(response).to have_http_status :forbidden
    end
  end

  describe "has_one detach" do
    it "does not detach a record other than the one in the URL" do
      users_post = create :post, user: admin_user
      someone_elses_post = create :post, user: other_user

      expect {
        delete "/admin/resources/users/#{admin_user.to_param}/post/#{someone_elses_post.to_param}"
      }.to raise_error ActiveRecord::RecordNotFound

      expect(admin_user.reload.post).to eq users_post
    end
  end

  # A record created from a parent's panel is attached to the parent the `via_*` params name.
  describe "creating through a parent's panel" do
    def create_through(parent, resource, relation, scope: resource.singularize, type: nil, **attributes)
      post "/admin/resources/#{resource}", params: {
        scope => attributes,
        :via_relation => relation,
        :via_association_type => type,
        :via_resource_class => "Avo::Resources::#{parent.class}",
        :via_record_id => parent.to_param
      }.compact
    end

    let(:user_attributes) { {first_name: "A", last_name: "User", email: "a@user.com", password: "passpasspass", password_confirmation: "passpasspass"} }

    # Review has a `user`, but a user's page has no reviews panel to create one from.
    it "saves the parent the form sends, not the one the via params name, when the parent has no panel for it" do
      create_through(other_user, "reviews", "user", body: "A review", user_id: admin_user.id)

      expect(Review.last.user).to eq admin_user
    end

    it "does not attach the record to a parent whose panel lists it through another association" do
      # A team lists its reviews as their `reviewable`, and a user lists projects through a join table.
      team = create :team, id: other_user.id

      create_through(team, "reviews", "user", body: "A review")
      create_through(other_user, "projects", "user", name: "A project", users_required: 10)

      expect(Review.last.user_id).to be_nil
      expect(Project.last.user_id).to be_nil
    end

    # A user's teams panel creates plain memberships. `admins` shares its join table and makes the user an admin.
    it "does not attach the record over an association the panel's own link does not name" do
      create_through(other_user, "teams", "admins", name: "A team")

      expect(TeamMembership.where(user: other_user)).to be_empty
    end

    # A user's own projects hang on a foreign key, while a project reaches its users over a join table.
    it "does not write a join row through a panel that lists the records over a foreign key" do
      allow_any_instance_of(Avo::Resources::User).to receive(:fields) { |resource| resource.field :owned_projects, as: :has_many }

      with_association(User, :has_many, :owned_projects, class_name: "Project", foreign_key: :user_id) do
        create_through(other_user, "projects", "users", name: "A project", users_required: 10)
      end

      expect(Project.last.users).to be_empty
    end

    # The usual way to join a polymorphic association is a second belongs_to on its key, for one type.
    it "does not attach the record over another association that shares a polymorphic key" do
      project = create :project
      create :post, id: project.id

      with_association(Comment, :belongs_to, :post_alias, class_name: "Post", foreign_key: :commentable_id, optional: true) do
        create_through(project, "comments", "post_alias", body: "A comment", commentable_type: "Post")
      end

      expect(Comment.last.commentable_id).to be_nil
    end

    it "does not attach the record through a panel its resource hides" do
      allow_any_instance_of(Avo::Resources::User).to receive(:fields) do |resource|
        resource.field :fish, as: :has_one, visible: -> { false }
      end

      create_through(other_user, "fish", "user", name: "A fish")

      expect(Fish.last.user_id).to be_nil
    end

    # A post lists its comments with the PhotoComment resource, so that is the resource its panel creates them in.
    it "does not attach the record through a resource other than the one the panel lists" do
      post_record = create :post

      create_through(post_record, "comments", "commentable", body: "A comment")

      expect(Comment.last.commentable_id).to be_nil
    end

    # A link shows its course as a belongs_to field, so its page has no has_one panel to create a course from.
    it "does not set the created record on a parent's belongs_to that no has_one panel shows" do
      course = create :course
      link = create :course_link, course: course

      post "/admin/resources/courses", params: {
        course: {name: "Forged course"},
        via_relation: "course",
        via_association_type: "belongs_to",
        via_resource_class: "Avo::Resources::CourseLink",
        via_record_id: link.to_param
      }

      expect(Course.find_by(name: "Forged course")).to be_present
      expect(link.reload.course).to eq course
    end

    # Rails leaves an invalid join record unsaved without raising, so the team's own save still answers true.
    it "leaves no record behind when the join record of a has_one over a join model is invalid" do
      team = create :team
      ENV["MEMBERSHIP_FAIL"] = "true"

      expect {
        create_through(team, "users", "admin", type: "has_one_through", **user_attributes)
      }.not_to change { [User.count, TeamMembership.count] }

      expect(response.body).to include "Team membership dummy fail."
    ensure
      ENV.delete("MEMBERSHIP_FAIL")
    end

    # A scope can hide the admin while the join row stays, so the panel is empty and Rails repoints that row.
    it "leaves no record behind when the join record it would repoint is invalid" do
      team = create :team
      team.update!(admin: create(:user, active: false))
      allow_any_instance_of(Avo::Resources::Team).to receive(:fields) { |resource| resource.field :active_admin, as: :has_one }
      ENV["MEMBERSHIP_FAIL"] = "true"

      with_association(Team, :has_one, :active_admin, -> { where(active: true) }, through: :admin_membership, source: :user) do
        expect { create_through(team, "users", "active_admin", type: "has_one_through", **user_attributes) }.not_to change(User, :count)
      end
    ensure
      ENV.delete("MEMBERSHIP_FAIL")
    end

    # Nested, and its source is a has_one, so Rails raises on assigning it. Its panel offers no Create to forge.
    it "creates the record unlinked when the has_one over a join model it names cannot be written" do
      team = create :team
      allow_any_instance_of(Avo::Resources::Team).to receive(:fields) { |resource| resource.field :admin_post, as: :has_one }

      with_association(Team, :has_one, :admin_post, through: :admin, source: :post) do
        create_through(team, "posts", "admin_post", type: "has_one_through", name: "A post")
      end

      expect(Post.find_by(name: "A post")).to be_present
    end

    it "leaves no record behind when the join record it would repoint is not saved" do
      team = create :team
      team.update!(admin: create(:user, active: false))
      allow_any_instance_of(Avo::Resources::Team).to receive(:fields) { |resource| resource.field :active_admin, as: :has_one }
      ENV["MEMBERSHIP_ABORT_SAVE"] = "true"

      with_association(Team, :has_one, :active_admin, -> { where(active: true) }, through: :admin_membership, source: :user) do
        expect { create_through(team, "users", "active_admin", type: "has_one_through", **user_attributes) }.not_to change(User, :count)
      end
    ensure
      ENV.delete("MEMBERSHIP_ABORT_SAVE")
    end

    it "leaves no record behind when the join record of a has_many over a join model is invalid" do
      team = create :team
      ENV["MEMBERSHIP_FAIL"] = "true"

      expect {
        create_through(team, "users", "admins", type: "has_many_through", **user_attributes)
      }.not_to change { [User.count, TeamMembership.count] }

      expect(response.body).to include "Team membership dummy fail."
    ensure
      ENV.delete("MEMBERSHIP_FAIL")
    end

    # Without its own savepoint, the rollback would end at the host's transaction and keep the unlinked record.
    it "leaves no record behind when the request runs inside the host's own transaction" do
      team = create :team
      ENV["MEMBERSHIP_FAIL"] = "true"

      ActiveRecord::Base.transaction do
        expect {
          create_through(team, "users", "admin", type: "has_one_through", **user_attributes)
        }.not_to change(User, :count)
      end
    ensure
      ENV.delete("MEMBERSHIP_FAIL")
    end

    # A user's page offers "Create new" for their fish only while they have none.
    it "does not attach the record through a has_one panel that already holds a record" do
      create :fish, user: other_user

      create_through(other_user, "fish", "user", name: "A second fish")

      expect(Fish.where(user: other_user).count).to eq 1
    end

    it "attaches the parent from a panel its resource declares only for the edit view" do
      project = create :project
      allow_any_instance_of(Avo::Resources::Project).to receive(:fields) do |resource|
        resource.field :comments, as: :has_many if resource.view.edit?
      end

      create_through(project, "comments", "commentable", body: "A comment")

      expect(Comment.last.commentable).to eq project
    end

    # A team's locations have no resource of their own, and hang on the same `team_id` as its memberships.
    it "attaches the parent from a panel declared after one whose model has no resource" do
      team = create :team
      allow_any_instance_of(Avo::Resources::Team).to receive(:fields) do |resource|
        resource.field :locations, as: :has_many
        resource.field :memberships, as: :has_many
      end

      create_through(team, "memberships", "team", scope: "team_membership", level: "beginner", user_id: other_user.id)

      expect(TeamMembership.last.team).to eq team
    end

    # A has_one panel inside a panel's tabs still shows its "Create new" button.
    it "attaches the parent from a panel declared in tabs inside a panel" do
      Avo::Resources::User.with_temporary_items do
        panel { tabs { tab(title: "Pets") { field :fish, as: :has_one } } }
      end

      create_through(other_user, "fish", "user", name: "A fish")

      expect(Fish.last.user).to eq other_user
    ensure
      Avo::Resources::User.restore_items_from_backup
    end

    it "takes a polymorphic parent's type from the parent, not from the form" do
      project = create :project
      create :post, id: project.id

      create_through(project, "comments", "commentable", body: "A comment", commentable_type: "Post")

      expect(Comment.last.commentable).to eq project
    end

    context "with a policy" do
      before do
        allow(Avo.configuration).to receive(:authorization_enabled?).and_return(true)
        allow_any_instance_of(Avo::Services::AuthorizationService).to receive(:has_method?).and_return(true)
      end

      it "does not attach the record when the parent's create_<association>? denies it" do
        project = create :project
        deny_when { |action, _service, record| action == :create_comments && record == project }

        create_through(project, "comments", "commentable", body: "A comment")

        expect(Comment.last.commentable_id).to be_nil
      end

      it "does not attach the record through a has_one panel whose parent's policy has no create_<field>? under explicit_authorization" do
        allow_any_instance_of(Avo::Services::AuthorizationService).to receive(:has_method?) { |_service, method, **| method.to_s != "create_fish?" }

        create_through(other_user, "fish", "user", name: "A fish")

        expect(Fish.last.user_id).to be_nil
      end

      it "does not attach a denied record when the parent's panel is nested in its form" do
        project = create :project
        allow_any_instance_of(Avo::Resources::Project).to receive(:fields) do |resource|
          resource.field :comments, as: :has_many, nested: true
        end
        deny_when { |action, _service, record| action == :create_comments && record == project }

        create_through(project, "comments", "commentable", body: "A comment")

        expect(Comment.last.commentable_id).to be_nil
      end

      # The policy many hosts write for a child: `record.user == user`.
      it "asks create? about the record with its parent set" do
        deny_when { |action, service| action == :create && service.record.try(:user_id) == other_user.id }

        create_through(other_user, "comments", "user", body: "A comment")

        expect(response).to have_http_status :forbidden
        expect(Comment.count).to eq 0
      end

      # A team's admin panel links by its own name, as a `has_one_through`. Named from the user's side, as `teams`,
      # the request is its members panel's.
      it "does not write a join row through a has_one panel unless the request is that panel's own" do
        team = create :team
        deny_when { |action| action.in?(%i[create_team_members create_admins]) }

        create_through(team, "users", "teams", **user_attributes)

        expect(team.memberships).to be_empty
      end

      it "asks create? again about a record attached to its parent through a join table" do
        deny_when { |action, service| action == :create && service.record.try(:users).to_a.include?(other_user) }

        create_through(other_user, "projects", "users", name: "A project", users_required: 10)

        expect(Project.count).to eq 0
      end
    end
  end

  # The index lists a parent's association named in params, as its panel does.
  describe "listing through a parent's association" do
    let!(:post_record) { create :post, user: admin_user, name: "Secret post" }

    before do
      allow(Avo.configuration).to receive(:authorization_enabled?).and_return(true)
      allow_any_instance_of(Avo::Services::AuthorizationService).to receive(:has_method?).and_return(true)
    end

    {
      index: ->(resource, user) { "/admin/resources/#{resource}?via_resource_class=Avo::Resources::User&via_record_id=#{user.to_param}&related_name=posts" }
    }.each do |endpoint, path|
      describe endpoint.to_s do
        it "lists the parent's association" do
          get path.call("posts", admin_user)

          expect(response).to have_http_status :ok
          expect(response.body).to include post_record.to_param
        end

        # The user's posts through the Spouse resource, so filtered by Spouse's policy scope instead of Post's.
        it "refuses a resource other than the one the association lists" do
          expect { get path.call("spouses", admin_user) }.to raise_error ActiveRecord::RecordNotFound
        end

        # Denies only the parent user, so a fix that asks the listed post instead still fails.
        it "refuses when the parent's view_<association>? denies it" do
          deny_when { |action, service| action == :view_posts && service.record == admin_user }

          get path.call("posts", admin_user)

          expect(response).to have_http_status :forbidden
        end
      end
    end
  end
end
