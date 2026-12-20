require "rails_helper"

RSpec.feature "create_through_record", type: :feature do
  # create post on user
  describe "belongs_to" do
    let(:url) { "/admin/resources/posts/new?via_relation=user&via_relation_class=User&via_record_id=#{admin.to_param}" }

    it "attaches the user to the post" do
      expect(Post.count).to eq 0
      visit url

      fill_in "post_name", with: "post name"
      save

      post = Post.first
      expect(post.user).to eq admin
      expect(current_path).to eq "/admin/resources/users/#{admin.slug}"
    end
  end

  describe "belongs_to comment" do
    let(:url) { "/admin/resources/comments/new?via_relation=user&via_relation_class=User&via_record_id=#{admin.to_param}" }

    it "attaches the user to the team" do
      expect(Comment.count).to eq 0
      visit url

      fill_in "comment_body", with: "Comment body"
      save

      comment = Comment.last
      expect(comment.user).to eq admin
      expect(current_path).to eq "/admin/resources/users/#{admin.slug}"
    end
  end

  # create person on spouse
  describe "has_many" do
    let!(:person) { create :person }
    let(:url) { "/admin/resources/spouses/new?via_relation=spouses&via_relation_class=Person&via_record_id=#{person.to_param}" }

    it "attaches the spouse to a person" do
      expect(Person.count).to eq 1
      expect(person.spouses.first).to be nil
      visit url

      fill_in "person_name", with: "Mary"
      save

      spouse = Spouse.last
      expect(person.spouses.first).to eq spouse
      expect(current_path).to eq "/admin/resources/people/#{person.id}"
    end
  end

  # create user on team
  describe "has_many through" do
    let!(:team) { create :team }
    let(:url) { "/admin/resources/users/new?via_relation=teams&via_relation_class=Team&via_record_id=#{team.to_param}" }

    it "attaches the user to the team" do
      expect(User.count).to eq 1 # the admin is there
      visit url

      fill_in "user_first_name", with: "first"
      fill_in "user_last_name", with: "last"
      fill_in "user_email", with: "user@email.com"
      fill_in "user_password", with: "passpasspass"
      fill_in "user_password_confirmation", with: "passpasspass"
      save

      user = User.last
      expect(user.teams.first).to eq team
      expect(current_path).to eq "/admin/resources/teams/#{team.id}"
    end
  end

  # The child's `teams` would write a plain membership, which the scoped admins panel does not list
  describe "a scoped has_many through, from its panel" do
    let!(:team) { create :team }

    it "adds the created record to the panel it was created from" do
      visit "/admin/resources/teams/#{team.to_param}/admins?turbo_frame=has_many_field_show_admins"
      click_on "Create new admin"

      fill_in "user_first_name", with: "New"
      fill_in "user_last_name", with: "Admin"
      fill_in "user_email", with: "new.admin@example.com"
      fill_in "user_password", with: "passpasspass"
      fill_in "user_password_confirmation", with: "passpasspass"
      save

      expect(team.reload.admins.map(&:email)).to eq ["new.admin@example.com"]
    end
  end

  # Rails cannot add to it from the user, and a comment has no `users` to add the user from
  describe "a has_many through that Rails cannot add to from the parent" do
    let!(:user) { create :user }

    around do |example|
      with_association(User, :has_many, :post_comments, through: :posts, source: :comments) do
        Avo::Resources::User.with_temporary_items { field :post_comments, as: :has_many, use_resource: Avo::Resources::Comment }
        example.run
      end
    ensure
      Avo::Resources::User.restore_items_from_backup
    end

    it "offers neither Create nor Attach" do
      visit "/admin/resources/users/#{user.to_param}/post_comments?turbo_frame=has_many_field_show_post_comments"

      expect(page).to have_text "No related record found"
      expect(page).not_to have_css "a[href*='/admin/resources/comments/new']"
      expect(page).not_to have_link "Attach comment"
    end
  end

  # create project on user
  describe "has_and_belongs_to_many" do
    let(:url) { "/admin/resources/projects/new?via_relation=users&via_relation_class=User&via_record_id=#{admin.to_param}" }

    it "attaches the user to the team" do
      expect(Project.count).to eq 0
      visit url

      fill_in "project_name", with: "Projy"
      fill_in "project_users_required", with: "15"
      save

      project = Project.last
      expect(project.users.first).to eq admin
      expect(current_path).to eq "/admin/resources/users/#{admin.to_param}"
    end
  end

  # create create comment on user
  describe "polymorphic" do
    let!(:project) { create :project }
    let(:url) { "/admin/resources/comments/new?via_relation=commentable&via_relation_class=Project&via_record_id=#{project.to_param}" }

    it "attaches the user to the team" do
      expect(Comment.count).to eq 0
      visit url

      fill_in "comment_body", with: "Comment body"
      save

      comment = Comment.first
      expect(comment.commentable).to eq project
      expect(project.comments.first).to eq comment
      expect(current_path).to eq "/admin/resources/projects/#{project.id}"
    end
  end
end
