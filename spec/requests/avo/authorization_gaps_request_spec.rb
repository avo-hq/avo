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

      expect(response).to have_http_status :redirect
      expect(post_record.reload).to have_attributes(user_id: other_user.id, name: "Theirs")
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

  describe "distribution chart" do
    it "refuses a chart of a resource whose index the policy denies" do
      deny_when { |action, _service| action == :index }

      get "/admin/projects/status/distribution_chart"

      expect(response).to have_http_status :redirect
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
    def create_through(parent, resource, relation, scope: resource.singularize, **attributes)
      post "/admin/resources/#{resource}", params: {
        scope => attributes,
        :via_relation => relation,
        :via_relation_class => parent.class.to_s,
        :via_resource_class => "Avo::Resources::#{parent.class}",
        :via_record_id => parent.to_param
      }
    end

    # Gives a model an association the dummy app lacks, for one example.
    def with_association(model, macro, name, **options)
      reflections = model._reflections
      model.public_send(macro, name, **options)
      yield
    ensure
      model._reflections = reflections
      model.clear_reflections_cache
    end

    # Review has a `user`, but a user's page has no reviews panel to create one from.
    it "saves the parent the form sends, not the one the via params name, when the parent has no panel for it" do
      create_through(other_user, "reviews", "user", body: "A review", user_id: admin_user.id)

      expect(Review.last.user).to eq admin_user
    end

    # A team lists its reviews as their `reviewable`, not as their `user`.
    it "does not attach the record to a parent whose panel lists it through another association" do
      team = create :team, id: other_user.id

      create_through(team, "reviews", "user", body: "A review")

      expect(Review.last.user_id).to be_nil
    end

    # A team has `team_members` and an `admin` over one join table, and a user's teams panel links to one of them.
    it "does not attach the record over an association the panel's own link does not name" do
      create_through(other_user, "teams", "team_members", name: "A team")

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
        panel { tabs { tab("Pets") { field :fish, as: :has_one } } }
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

        expect(Comment.count).to eq 0
      end

      # A team's admin panel links with `via_association_type=has_one`. Without it the request is its members panel's.
      it "does not write a join row through a has_one panel unless the request is that panel's own" do
        team = create :team
        allow_any_instance_of(Avo::Services::AuthorizationService).to receive(:has_method?) { |_service, method, **| method.to_s != "create_admin?" }
        deny_when { |action| action.in?(%i[create_team_members create_admins]) }

        create_through(team, "users", "teams", first_name: "A", last_name: "User", email: "a@user.com", password: "passpasspass", password_confirmation: "passpasspass")

        expect(team.memberships).to be_empty
      end

      it "asks create? again about a record attached to its parent through a join table" do
        deny_when { |action, service| action == :create && service.record.try(:users).to_a.include?(other_user) }

        create_through(other_user, "projects", "users", name: "A project", users_required: 10)

        expect(Project.count).to eq 0
      end
    end
  end

  # The search endpoint and the association chart list a parent's association named in params, as its panel does.
  describe "listing through a parent's association" do
    let!(:post_record) { create :post, user: admin_user, name: "Secret post" }

    before do
      allow(Avo.configuration).to receive(:authorization_enabled?).and_return(true)
      allow_any_instance_of(Avo::Services::AuthorizationService).to receive(:has_method?).and_return(true)
    end

    def search_path(resource)
      "/admin/avo_api/#{resource}/search?q=Secret&via_association=has_many&via_association_id=posts&via_reflection_class=User&via_reflection_id=#{admin_user.to_param}&via_reflection_view=show"
    end

    it "lists the parent's association" do
      get search_path("posts")

      expect(response).to have_http_status :ok
      expect(response.body).to include post_record.to_param
    end

    # The user's posts through the Spouse resource, so filtered by Spouse's policy scope instead of Post's.
    it "refuses a resource other than the one the association lists" do
      expect { get search_path("spouses") }.to raise_error ActiveRecord::RecordNotFound
    end

    # Denies only the parent user, so a fix that asks the listed post instead still fails.
    it "refuses when the parent's view_<association>? denies it" do
      deny_when { |action, service| action == :view_posts && service.record == admin_user }

      get search_path("posts")

      expect(response).to have_http_status :redirect
    end

    it "refuses an association chart when the parent's view_<association>? denies it" do
      deny_when { |action, service| action == :view_projects && service.record == admin_user }

      get "/admin/projects/status/distribution_chart?via_record_id=#{admin_user.to_param}&via_resource_class=Avo::Resources::User&association_name=projects"

      expect(response).to have_http_status :redirect
    end
  end

  describe "search through a belongs_to field" do
    # Brother is a model with no resource of its own.
    let!(:brother) { Brother.create!(name: "Not in Avo") }

    def search_users_for_a_new_review(parent_class:, parent_id:)
      get "/admin/avo_api/users/search", params: {
        q: "a", via_association: "belongs_to", via_association_id: "user", via_reflection_class: "Review",
        via_reflection_view: "new", via_relation: "reviewable", via_parent_resource_class: parent_class, via_parent_resource_id: parent_id
      }
    end

    it "does not look up a record of a model that has no resource" do
      [brother.id, brother.id + 1].each do |id|
        search_users_for_a_new_review parent_class: "Brother", parent_id: id

        expect(response).to have_http_status :ok
      end
    end

    it "still searches when the parent's model has a resource" do
      search_users_for_a_new_review parent_class: "Project", parent_id: create(:project).id

      expect(response).to have_http_status :ok
      expect(response.parsed_body).to have_key "users"
    end
  end
end
