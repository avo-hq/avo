require "rails_helper"

RSpec.describe "Writing form params", type: :request do
  let(:admin_user) { create :user, roles: {admin: true} }

  before { login_as admin_user }

  after { [Avo::Resources::Comment, Avo::Resources::Membership, Avo::Resources::Fish].each(&:restore_items_from_backup) }

  it "writes a param through the field the form shows, when the field is declared once per view" do
    Avo::Resources::Comment.with_temporary_items do
      field :body, as: :textarea, only_on: :forms, update_using: -> { value.upcase }
      field :body, as: :textarea, only_on: :show
    end
    comment = create :comment

    put "/admin/resources/comments/#{comment.to_param}", params: {comment: {body: "shouting"}}

    expect(comment.reload.body).to eq "SHOUTING"
  end

  it "writes a param through the field the form shows, when a panel the form hides declares it too" do
    Avo::Resources::Comment.with_temporary_items do
      card only_on: :forms do
        field :body, as: :textarea, update_using: -> { value.upcase }
      end
      panel only_on: :show do
        field :body, as: :textarea
      end
    end
    comment = create :comment

    put "/admin/resources/comments/#{comment.to_param}", params: {comment: {body: "shouting"}}

    expect(comment.reload.body).to eq "SHOUTING"
  end

  it "writes a field in a tab of a tab group declared inside a panel" do
    Avo::Resources::Comment.with_temporary_items do
      panel do
        tabs do
          tab title: "Body" do
            field :body, as: :textarea
          end
        end
      end
    end
    comment = create :comment

    put "/admin/resources/comments/#{comment.to_param}", params: {comment: {body: "typed"}}

    expect(comment.reload.body).to eq "typed"
  end

  it "writes the fields the form shows when the request's resource leaves out a field the form showed" do
    Avo::Resources::Comment.with_temporary_items do
      field :posted_at, as: :date_time, default: -> { Time.current }
      field :user, as: :belongs_to
      field :body, as: :textarea
    end
    # A per-record field policy: the New form's default shows the field, the request's bare record does not
    allow_any_instance_of(Avo::Resources::Comment).to receive(:get_field_definitions).and_wrap_original do |original, **options|
      original.call(**options).reject { |field| field.id == :user && original.receiver.record&.posted_at.blank? }
    end

    post "/admin/resources/comments", params: {comment: {body: "typed", posted_at: "2026-01-01 10:00:00"}}

    expect(Comment.last.body).to eq "typed"
  end

  it "keeps a polymorphic belongs_to's type when only its id is sent" do
    comment = create :comment, commentable: create(:project)
    other_project = create :project

    put "/admin/resources/comments/#{comment.to_param}", params: {comment: {commentable_id: other_project.to_param}}

    expect(comment.reload.commentable).to eq other_project
  end

  it "keeps a polymorphic belongs_to's record when only its current type is sent" do
    post_record = create :post
    comment = create :comment, commentable: post_record

    put "/admin/resources/comments/#{comment.to_param}", params: {comment: {commentable_type: "Post"}}

    expect(response).to have_http_status(302)
    expect(comment.reload.commentable).to eq post_record
  end

  it "refuses a polymorphic belongs_to's new type sent without its id, even when a record of that type has the current id" do
    post_record = create :post
    comment = create :comment, commentable: post_record
    create :project, id: post_record.id

    put "/admin/resources/comments/#{comment.to_param}", params: {comment: {commentable_type: "Project"}}

    expect(response).to have_http_status(422)
    expect(Capybara.string(response.body)).to have_css("[data-field-id='commentable'] .field-wrapper__error", text: "Commentable is invalid")
    expect(comment.reload.commentable).to eq post_record
  end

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
    expect(Capybara.string(response.body)).to have_field("fields[level]", disabled: true)

    post "/admin/resources/teams/#{team.to_param}/team_members", params: {fields: {related_id: member.to_param, level: "admin"}, view: "show"}, as: :turbo_stream

    expect(team.memberships.sole).to have_attributes(user: member, level: nil)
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

    expect(team.memberships.sole).to have_attributes(user: member, level: "admin")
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

  # The dummy app raises on a param the controller does not permit. An app on Rails' default drops it.
  describe "a param the form does not show" do
    # A request that raises sends no session cookie back, so the next one signs in again
    def expect_refused(&request)
      expect(&request).to raise_error(ActionController::UnpermittedParameters)
      login_as admin_user
    end

    # A regex, not Capybara: a nested form's inputs sit in a <template> until the user adds a row
    def proofs = response.body.scan(/name="avo_rendered_fields\[\]" value="([^"]+)"/).flatten

    def proof_for(resource_class, record, field_id)
      resource = resource_class.new(record:, view: :edit).detect_fields
      resource.rendered_field_token(resource.get_field(field_id))
    end

    it "is refused for the primary key behind the id field, on update and on create" do
      comment = create :comment

      expect_refused { put "/admin/resources/comments/#{comment.to_param}", params: {comment: {id: 987_654}} }
      expect_refused { post "/admin/resources/comments", params: {comment: {id: 987_654, body: "new"}} }
      expect(Comment.pluck(:id)).to eq [comment.id]
    end

    it "is refused for a field in a panel or a tab hidden from the form" do
      Avo::Resources::Comment.with_temporary_items do
        panel title: "Only on show", only_on: :show do
          field :body, as: :textarea
        end
        tabs do
          tab title: "Never visible", visible: -> { false } do
            field :posted_at, as: :date_time
          end
        end
        panel title: "Tabs in a panel" do
          tabs do
            tab title: "Never visible either", visible: -> { false } do
              field :user, as: :belongs_to
            end
          end
        end
      end
      comment = create :comment, body: "kept", posted_at: nil

      expect_refused { put "/admin/resources/comments/#{comment.to_param}", params: {comment: {body: "crafted"}} }
      expect_refused { put "/admin/resources/comments/#{comment.to_param}", params: {comment: {posted_at: "2026-01-01 10:00:00"}} }
      expect_refused { put "/admin/resources/comments/#{comment.to_param}", params: {comment: {user_id: admin_user.to_param}} }
      expect(comment.reload).to have_attributes(body: "kept", posted_at: nil, user_id: nil)
    end

    it "is refused for a field in the sidebar of a panel the form does not render" do
      Avo::Resources::Comment.with_temporary_items do
        field :posted_at, as: :date_time
        panel title: "Show only body" do
          field :tiny_name, as: :text, only_on: :show
          sidebar do
            field :body, as: :textarea
          end
        end
      end
      comment = create :comment, body: "kept"

      expect_refused { put "/admin/resources/comments/#{comment.to_param}", params: {comment: {body: "crafted"}} }
      expect(comment.reload.body).to eq "kept"
    end

    it "leaves alone the visible block of a panel that has nothing on the form" do
      Avo::Resources::Comment.with_temporary_items do
        field :body, as: :textarea
        panel title: "Author", visible: -> { resource.record.user.first_name.present? } do
          field :tiny_name, as: :text, only_on: :show
        end
      end

      post "/admin/resources/comments", params: {comment: {body: "typed"}}

      expect(Comment.pluck(:body)).to eq ["typed"]
    end

    it "is judged on create as the New form shows it, with that form's view and default values" do
      Avo::Resources::Comment.with_temporary_items do
        field :posted_at, as: :date_time, default: -> { Time.current }
        panel title: "Shown with the default", visible: -> { resource.view.new? && resource.record.posted_at.present? } do
          field :body, as: :textarea
        end
        panel title: "Hidden with the default", visible: -> { resource.record.posted_at.blank? } do
          field :user, as: :belongs_to
        end
      end
      user = create :user

      post "/admin/resources/comments", params: {comment: {body: "typed"}}
      expect(Comment.last).to have_attributes(body: "typed", posted_at: nil)

      expect_refused { post "/admin/resources/comments", params: {comment: {body: "other", user_id: user.to_param}} }
    end

    it "is written for a field in a sidebar, which the form shows whatever the sidebar's own options say" do
      Avo::Resources::Comment.with_temporary_items do
        panel do
          field :body, as: :textarea
          sidebar only_on: :show do
            field :posted_at, as: :date_time
          end
        end
      end
      comment = create :comment, posted_at: nil

      put "/admin/resources/comments/#{comment.to_param}", params: {comment: {posted_at: "2026-01-01 10:00:00"}}

      expect(comment.reload.posted_at).to be_present
    end

    it "is written for a hidden field whose input a resource tool drew on that record's form, in any language" do
      I18n.backend.store_translations(:pt, avo: {resource_translations: {city: {one: "Cidade", other: "Cidades"}}})
      city = create :city, name: "kept"
      other = create :city, name: "kept"

      get "/admin/resources/cities/#{city.to_param}/edit", params: {force_locale: :pt}
      proof = proofs
      put "/admin/resources/cities/#{city.to_param}", params: {avo_rendered_fields: proof, city: {name: "from the tool"}}
      expect(city.reload.name).to eq "from the tool"

      expect_refused { put "/admin/resources/cities/#{city.to_param}", params: {city: {name: "crafted"}} }
      expect_refused {
        put "/admin/resources/cities/#{other.to_param}", params: {avo_rendered_fields: proof, city: {name: "crafted"}}
      }
      expect_refused {
        post "/admin/resources/cities?id=#{city.to_param}", params: {avo_rendered_fields: proof, city: {name: "crafted"}}
      }
      borrowed = proof_for(Avo::Resources::Fish, other, :name)
      expect_refused {
        put "/admin/resources/cities/#{other.to_param}", params: {avo_rendered_fields: [borrowed], city: {name: "crafted"}}
      }
      expect(other.reload.name).to eq "kept"
    ensure
      I18n.backend.reload!
    end

    it "is written for a hidden field whose param a tool's input writes under another name, as a belongs_to does" do
      Avo::Resources::Membership.with_temporary_items do
        field :level, as: :text
        field :user, as: :belongs_to, hide_on: :forms
        field :team_id, as: :number, hide_on: :forms
        tool Avo::ResourceTools::TeamMembershipToolPlayground, show_on: :forms
      end
      membership = TeamMembership.create!(user: create(:user), team: create(:team), level: "beginner")
      team = create :team

      get "/admin/resources/memberships/#{membership.to_param}/edit"
      put "/admin/resources/memberships/#{membership.to_param}", params: {avo_rendered_fields: proofs, team_membership: {team_id: team.id}}
      expect(membership.reload.team).to eq team
    end

    it "is written for a hidden field a tool drew when the record's param changed after the form was drawn" do
      Avo::Resources::Membership.with_temporary_items do
        field :level, as: :text
        field :team_id, as: :number, hide_on: :forms
        tool Avo::ResourceTools::TeamMembershipToolPlayground, show_on: :forms
      end
      allow_any_instance_of(TeamMembership).to receive(:to_param) { |membership| "#{membership.id}-#{membership.level}" }
      membership = TeamMembership.create!(user: create(:user), team: create(:team), level: "beginner")
      team = create :team

      get "/admin/resources/memberships/#{membership.to_param}/edit"
      proof = proofs
      form_url = "/admin/resources/memberships/#{membership.to_param}"
      membership.update_columns(level: "advanced")

      put form_url, params: {avo_rendered_fields: proof, team_membership: {team_id: team.id}}
      expect(membership.reload.team).to eq team
    end

    it "is refused for a hidden field whose param an input of a nested form writes" do
      Avo::Resources::Fish.with_temporary_items do
        field :name, as: :text
        field :user, as: :belongs_to, hide_on: :forms
        tool Avo::ResourceTools::NestedFishReviews, only_on: :new
      end
      user = create :user

      get "/admin/resources/fish/new"
      expect_refused { post "/admin/resources/fish", params: {avo_rendered_fields: proofs, fish: {name: "nemo", user_id: user.id}} }
    end

    it "is refused for a hidden field whose input a tool drew outside the New and Edit forms" do
      Avo::Resources::Comment.with_temporary_items do
        field :body, as: :textarea, hide_on: :forms
        tool Avo::ResourceTools::QuickEdit
      end
      comment = create :comment, body: "kept"

      get "/admin/resources/comments/#{comment.to_param}"
      expect_refused { put "/admin/resources/comments/#{comment.to_param}", params: {avo_rendered_fields: proofs, comment: {body: "crafted"}} }
    end

    it "is refused for a hidden field a tool drew on a form page that asks for the other form's view" do
      Avo::Resources::Membership.with_temporary_items do
        field :level, as: :text
        field :team_id, as: :number, hide_on: :forms
        tool Avo::ResourceTools::TeamMembershipToolPlayground, only_on: :forms if view.new?
      end
      membership = TeamMembership.create!(user: create(:user), team: create(:team), level: "beginner")
      other_team = create :team

      get "/admin/resources/memberships/#{membership.to_param}/edit", params: {view: "new"}
      expect_refused {
        put "/admin/resources/memberships/#{membership.to_param}", params: {avo_rendered_fields: proofs, team_membership: {team_id: other_team.id}}
      }
    end

    it "is written for a hidden field a tool drew on the New form when that form refreshes itself" do
      get "/admin/resources/cities/new"
      post "/admin/resources/cities/new", params: {react_on: "city_population", avo_rendered_fields: proofs, city: {name: "from the tool"}}

      expect(response.body).to include("from the tool")
    end

    it "names the record in a proof by its param, never by the primary key the param hides" do
      record = create :post
      payload = Base64.decode64(proof_for(Avo::Resources::Post, record, :name).split("--").first)

      expect(payload).to include("/#{record.to_param}\"")
      expect(payload).not_to include("/#{record.id}\"")
    end
  end
end
