require "rails_helper"

RSpec.feature "CreateHasOne", type: :feature do
  let!(:user) { create :user }

  it "policy applied" do
    visit "admin/resources/users/#{user.id}?active_tab_title=Fish&tab_turbo_frame=avo-tabgroup-2"

    expect(page).to have_text "Attach fish"
    expect(page).not_to have_text "Create fish"
  end

  describe "Attach and Create when the parent's policy has no attach_fish? or create_fish?" do
    before do
      allow(Avo.configuration).to receive(:authorization_enabled?).and_return(true)
      allow_any_instance_of(Avo::Services::AuthorizationService).to receive(:has_method?) { |_service, method, **| !method.to_s.in?(%w[attach_fish? create_fish?]) }
    end

    # The attach and create requests refuse a missing method under explicit_authorization, so no button may lead there.
    it "are hidden under explicit_authorization" do
      visit "admin/resources/users/#{user.id}?active_tab_title=Fish&tab_turbo_frame=avo-tabgroup-2"

      expect(page).to have_text "Fish"
      expect(page).not_to have_text "Attach fish"
      expect(page).not_to have_text "Create new fish"
    end

    it "are offered without explicit_authorization" do
      allow(Avo.configuration).to receive(:explicit_authorization).and_return(false)

      visit "admin/resources/users/#{user.id}?active_tab_title=Fish&tab_turbo_frame=avo-tabgroup-2"

      expect(page).to have_text "Attach fish"
      expect(page).to have_text "Create new fish"
    end
  end

  it "creates new post" do
    visit "admin/resources/users/#{user.id}?active_tab_title=Main+post&tab_turbo_frame=avo-resources-items-tabgroup-5"

    click_on "Create new main post"

    expect(page).to have_current_path("/admin/resources/posts/new?via_association_type=has_one&via_record_id=#{user.slug}&via_relation=user&via_relation_class=User&via_resource_class=Avo%3A%3AResources%3A%3AUser")
    expect(page).to have_text user.name

    fill_in "post_name", with: "Main post name"
    save

    expect(page).to have_text "Post was successfully created."
    expect(page).to have_current_path("/admin/resources/users/#{user.slug}")

    visit "/admin/resources/users/#{user.id}/post/#{user.post.slug}?turbo_frame=has_one_field_show_post"

    expect(page).to have_text "Detach main post"
    expect(page).to have_text "Main post name"
  end

  describe "a has_one without an inverse" do
    let!(:course) { create :course }

    before do
      Avo::Resources::Course.with_temporary_items do
        field :name, as: :text
        field :featured_link, as: :has_one
      end
    end

    after { Avo::Resources::Course.restore_items_from_backup }

    it "creates a record linked to the parent through its belongs_to" do
      expect(Course.reflect_on_association(:featured_link).inverse_of).to be_nil

      visit "/admin/resources/courses/#{course.to_param}"
      click_on "Create new featured link"

      fill_in "course_link_link", with: "https://example.com/featured"
      save

      expect(page).to have_text "Course link was successfully created."
      expect(course.reload.featured_link.link).to eq "https://example.com/featured"
    end
  end

  describe "a has_one through a join model" do
    let!(:team) { create :team }

    before do
      Avo::Resources::Team.with_temporary_items do
        field :name, as: :text
        field :admin, as: :has_one
      end
    end

    after { Avo::Resources::Team.restore_items_from_backup }

    it "creates a record linked to the parent through the join model" do
      visit "/admin/resources/teams/#{team.to_param}"
      click_on "Create new admin"

      fill_in "user_first_name", with: "New"
      fill_in "user_last_name", with: "Admin"
      fill_in "user_email", with: "new.admin@example.com"
      fill_in "user_password", with: "passpasspass"
      fill_in "user_password_confirmation", with: "passpasspass"
      save

      expect(page).to have_current_path "/admin/resources/teams/#{team.to_param}"
      expect(team.reload.admin&.email).to eq "new.admin@example.com"
      expect(team.admin_membership.level).to eq "admin"
    end
  end

  describe "a has_one through a join model that Rails cannot write" do
    let!(:team) { create :team }

    # Nested, and its source is a has_one: assigning it raises
    around do |example|
      with_association(Team, :has_one, :admin_post, through: :admin, source: :post) do
        Avo::Resources::Team.with_temporary_items do
          field :name, as: :text
          field :admin_post, as: :has_one
        end
        example.run
      end
    ensure
      Avo::Resources::Team.restore_items_from_backup
    end

    it "offers neither Attach nor Create" do
      visit "/admin/resources/teams/#{team.to_param}"

      expect(page).to have_text "Admin post"
      expect(page).not_to have_link "Attach admin post"
      expect(page).not_to have_link "Create new admin post"
    end
  end

  describe "a has_one field on a belongs_to" do
    let!(:link) { create :course_link, course: nil }

    before do
      Avo::Resources::CourseLink.with_temporary_items do
        field :link, as: :text
        field :course, as: :has_one
      end
    end

    after { Avo::Resources::CourseLink.restore_items_from_backup }

    it "sets the created record on the parent, which holds the key" do
      expect(Course::Link.reflect_on_association(:course).inverse_of).to be_nil

      visit "/admin/resources/course_links/#{link.to_param}"
      click_on "Create new course"

      fill_in "course_name", with: "Linked course"
      save

      expect(page).to have_text "Course created!"
      expect(link.reload.course&.name).to eq "Linked course"
    end
  end
end
