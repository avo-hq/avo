require "rails_helper"

RSpec.describe "Actions", type: :request do
  let(:admin_user) { create :user, roles: {admin: true} }

  before do
    login_as admin_user
  end

  describe "cross-resource action execution" do
    # Security: an action registered on one resource must not be executable
    # through an unrelated resource endpoint. Previously, `action_class` walked
    # all `Avo::BaseAction.descendants` and matched on `params[:action_id]`
    # without validating that the action was registered for the current
    # resource, allowing privilege escalation (advisory: Illunight).
    it "does not execute an action that is not registered for the resource" do
      target = create(:user, roles: {admin: false})

      post "/admin/resources/posts/actions",
        params: {
          action_id: "Avo::Actions::ToggleAdmin",
          fields: {avo_resource_ids: target.id.to_s}
        },
        headers: {"Accept" => "text/vnd.turbo-stream.html"}

      expect(response).to have_http_status(:redirect)
      expect(target.reload.roles["admin"]).to be_falsey
    end

    it "still serves actions that are registered for the resource" do
      get "/admin/resources/users/actions",
        params: {action_id: "Avo::Actions::ToggleAdmin"}

      expect(response).to have_http_status(:ok)
    end
  end

  it "runs an action submitted without any fields" do
    post "/admin/resources/users/actions/Avo::Actions::Test::DoNothing", headers: {"Accept" => "text/vnd.turbo-stream.html"}

    expect(response).to have_http_status(:ok)
  end

  describe "modal_width" do
    around do |example|
      original = Avo::Actions::ToggleAdmin.modal_width
      example.run
      Avo::Actions::ToggleAdmin.modal_width = original
    end

    it "opens the modal at the component's default width" do
      get "/admin/resources/users/actions", params: {action_id: "Avo::Actions::ToggleAdmin"}

      expect(response.body).to include('class="modal modal--width-xl')
    end

    it "opens the modal at the width the action asks for" do
      Avo::Actions::ToggleAdmin.modal_width = :"4xl"

      get "/admin/resources/users/actions", params: {action_id: "Avo::Actions::ToggleAdmin"}

      expect(response.body).to include('class="modal modal--width-4xl')
    end
  end

  # avo-hq/avo#4032
  describe "hide_confirm_button and hide_cancel_button" do
    let(:confirm_button) { 'data-target="submit_action"' }
    let(:cancel_button) { 'data-action="click-&gt;modal#close"' }

    around do |example|
      original_hide_confirm_button = Avo::Actions::ToggleAdmin.hide_confirm_button
      original_hide_cancel_button = Avo::Actions::ToggleAdmin.hide_cancel_button
      example.run
      Avo::Actions::ToggleAdmin.hide_confirm_button = original_hide_confirm_button
      Avo::Actions::ToggleAdmin.hide_cancel_button = original_hide_cancel_button
    end

    it "hides the confirm button" do
      Avo::Actions::ToggleAdmin.hide_confirm_button = true

      get "/admin/resources/users/actions", params: {action_id: "Avo::Actions::ToggleAdmin"}

      expect(response.body).not_to include confirm_button
      expect(response.body).to include cancel_button
    end

    it "hides the cancel button" do
      Avo::Actions::ToggleAdmin.hide_cancel_button = true

      get "/admin/resources/users/actions", params: {action_id: "Avo::Actions::ToggleAdmin"}

      expect(response.body).to include confirm_button
      expect(response.body).not_to include cancel_button
    end

    it "drops the empty footer when both buttons are hidden" do
      Avo::Actions::ToggleAdmin.hide_confirm_button = true
      Avo::Actions::ToggleAdmin.hide_cancel_button = true

      get "/admin/resources/users/actions", params: {action_id: "Avo::Actions::ToggleAdmin"}

      expect(response.body).not_to include "modal__controls"
    end

    it "resolves a block against the view the action was started from" do
      Avo::Actions::ToggleAdmin.hide_confirm_button = -> { view.index? }
      user = create(:user)

      get "/admin/resources/users/actions", params: {action_id: "Avo::Actions::ToggleAdmin", resource_view: "index"}

      expect(response.body).not_to include confirm_button

      get "/admin/resources/users/#{user.to_param}/actions", params: {action_id: "Avo::Actions::ToggleAdmin", resource_view: "show"}

      expect(response.body).to include confirm_button
    end
  end

  describe "request object in handle" do
    it "gives the handle method access to the current request" do
      target = create(:user)
      path = "/admin/resources/users/actions"

      post path,
        params: {
          action_id: "Avo::Actions::ShowRequestPath",
          fields: {avo_resource_ids: target.id.to_s}
        },
        headers: {"Accept" => "text/vnd.turbo-stream.html"}

      expect(flash[:success][:body]).to eq path
    end
  end

  # Rails answers UnknownFormat with a 406. A host's request spec that posts without Turbo got an Avo::ActionError instead.
  describe "a request that does not accept a Turbo Stream" do
    it "runs the action and leaves Rails' UnknownFormat as it is" do
      target = create(:user, roles: {})

      expect {
        post "/admin/resources/users/actions",
          params: {
            action_id: "Avo::Actions::ToggleAdmin",
            fields: {avo_resource_ids: target.id.to_s}
          }
      }.to raise_error(ActionController::UnknownFormat)
      expect(target.reload.roles["admin"]).to be true
    end
  end

  # avo-hq/avo#5098
  describe "when the app defines its own turbo_stream.redirect_to" do
    before do
      allow_any_instance_of(Turbo::Streams::TagBuilder).to receive(:redirect_to) do |builder, url, **|
        builder.turbo_stream_action_tag(:redirect_to, target: url)
      end
    end

    def redirect_url
      Nokogiri::HTML(response.body).at_css("turbo-stream[action='redirect_to']")["url"]
    end

    it "reloads the page the action was run from" do
      post "/admin/resources/users/actions",
        params: {action_id: "Avo::Actions::ShowRequestPath", fields: {avo_resource_ids: ""}},
        headers: {"Accept" => "text/vnd.turbo-stream.html", "Referer" => "http://www.example.com/admin/resources/users"}

      expect(redirect_url).to eq "http://www.example.com/admin/resources/users"
    end

    it "redirects to the path the action asks for" do
      post "/admin/resources/users/actions",
        params: {action_id: "Avo::Actions::Test::NoConfirmationPostsRedirect", fields: {avo_resource_ids: ""}},
        headers: {"Accept" => "text/vnd.turbo-stream.html"}

      expect(redirect_url).to eq "/admin/resources/posts"
    end
  end

  # The resource must be one whose `find_record` actually raises on a missing
  # id. `Avo::Resources::User` uses FriendlyId, whose array branch is
  # `where(slug: ids)` and quietly returns fewer rows, so it can never
  # reproduce this race. `Avo::Resources::Fish` is plain ActiveRecord and goes
  # through `query.find(ids)`, which raises.
  describe "selected records deleted before execution" do
    it "runs the action for the records that still exist" do
      remaining = create(:fish)
      deleted_id = create(:fish).tap(&:destroy!).to_param

      post "/admin/resources/fish/actions",
        params: {
          action_id: "Avo::Actions::ReleaseFish",
          fields: {avo_resource_ids: [remaining.to_param, deleted_id].join(",")}
        },
        headers: {"Accept" => "text/vnd.turbo-stream.html"}

      expect(response).to have_http_status(:ok)
      expect(flash[:success][:body]).to start_with "1 fish released"
    end

    it "runs the action with an empty query when every selected record is gone" do
      deleted_ids = 2.times.map { create(:fish).tap(&:destroy!).to_param }

      post "/admin/resources/fish/actions",
        params: {
          action_id: "Avo::Actions::ReleaseFish",
          fields: {avo_resource_ids: deleted_ids.join(",")}
        },
        headers: {"Accept" => "text/vnd.turbo-stream.html"}

      expect(response).to have_http_status(:ok)
      expect(flash[:success][:body]).to start_with "0 fish released"
    end

    it "runs the action for the records still in an array resource's list" do
      post "/admin/resources/movies/actions",
        params: {action_id: "Avo::Actions::Test::Query", fields: {avo_resource_ids: "3,1,999"}},
        headers: {"Accept" => "text/vnd.turbo-stream.html"}

      expect(flash[:success][:body]).to eq "succeed 2 selected"
    end
  end

  describe "polymorphic belongs_to field" do
    it "passes both the type and the id to handle" do
      review = create(:review)

      post "/admin/resources/reviews/actions",
        params: {
          action_id: "Avo::Actions::Test::ShowPolymorphicFields",
          fields: {
            avo_resource_ids: review.id.to_s,
            reviewable_type: "Post",
            reviewable_id: "12345"
          }
        },
        headers: {"Accept" => "text/vnd.turbo-stream.html"}

      expect(flash[:success][:body]).to eq "Post 12345"
    end
  end

  # avo-hq/avo#3848: with several records selected on the index, or none, the
  # action has no record, and a belongs_to field used to crash the modal.
  describe "belongs_to field without a single selected record" do
    # The apostrophe pins the option label's HTML escaping, which a random Faker name only hit now and then.
    let!(:user) { create(:user, last_name: "O'Conner") }
    let(:fish_ids) { create_list(:fish, 2).map(&:to_param).join(",") }

    it "opens the modal with several records selected" do
      get "/admin/resources/fish/actions",
        params: {
          action_id: "Avo::Actions::ReleaseFish",
          fields: {avo_resource_ids: fish_ids}
        }

      expect(response).to have_http_status(:ok)
      expect(response.body).to match(/<select[^>]*name="fields\[user_id\]"/)
      expect(response.body).to include "<option value=\"#{user.to_param}\">#{ERB::Util.html_escape(user.name)}</option>"
    end

    it "opens the modal with no record selected" do
      get "/admin/resources/fish/actions", params: {action_id: "Avo::Actions::ReleaseFish"}

      expect(response).to have_http_status(:ok)
      expect(response.body).to match(/<select[^>]*name="fields\[user_id\]"/)
    end

    it "passes the chosen record to handle" do
      post "/admin/resources/fish/actions",
        params: {
          action_id: "Avo::Actions::ReleaseFish",
          fields: {avo_resource_ids: fish_ids, user_id: user.to_param}
        },
        headers: {"Accept" => "text/vnd.turbo-stream.html"}

      expect(flash[:success][:body]).to eq "2 fish released with message '' by #{user.name}."
    end

    it "opens the modal of a polymorphic belongs_to with several records selected" do
      review_ids = create_list(:review, 2).map(&:to_param).join(",")

      get "/admin/resources/reviews/actions",
        params: {
          action_id: "Avo::Actions::Test::ShowPolymorphicFields",
          fields: {avo_resource_ids: review_ids}
        }

      expect(response).to have_http_status(:ok)
      expect(response.body).to match(/<select[^>]*name="fields\[reviewable_type\]"/)
    end
  end

  # avo-hq/avo#2190: the controller used to force `view` to :new on both the
  # action and the resource, so `view` in an action's blocks never said where
  # the action was started from, and fields hidden on the new view (badge)
  # never reached the modal.
  describe "the view the action was started from" do
    let(:action_id) { "Avo::Actions::Test::ShowView" }

    it "opens the modal with the index view" do
      get "/admin/resources/reviews/actions", params: {action_id: action_id, resource_view: "index"}

      expect(response.body).to include "view=index resource.view=index"
    end

    it "opens the modal with the show view" do
      review = create(:review)

      get "/admin/resources/reviews/#{review.id}/actions", params: {action_id: action_id, resource_view: "show"}

      expect(response.body).to include "view=show resource.view=show"
    end

    it "runs the action with the index view" do
      post "/admin/resources/reviews/actions",
        params: {
          action_id: action_id,
          resource_view: "index",
          fields: {avo_resource_ids: "", probe_hidden: "hidden-default"}
        },
        headers: {"Accept" => "text/vnd.turbo-stream.html"}

      expect(flash[:success][:body]).to eq "view=index resource.view=index probe_hidden=hidden-default"
    end

    it "renders every declared field, display-only ones included, with defaults prefilled" do
      get "/admin/resources/reviews/actions", params: {action_id: action_id, resource_view: "index"}

      expect(response.body).to include "Probe badge"
      expect(response.body).to match(/<input[^>]*name="fields\[probe_hidden\]"[^>]*>/)
      expect(response.body).to include 'value="hidden-default"'
      expect(response.body).to include 'value="text-default"'
    end

    it "keeps the edit view, and every field, when started from a record's edit page" do
      review = create(:review)

      get "/admin/resources/reviews/#{review.id}/actions", params: {action_id: action_id, resource_view: "edit"}

      expect(response.body).to include "view=edit resource.view=edit"
      # A badge is hidden on a resource's edit form; an action's field list is not a resource form.
      expect(response.body).to include "Probe badge"
    end

    it "keeps the index view for a row action, which posts to the record path" do
      review = create(:review)

      get "/admin/resources/reviews/#{review.id}/actions", params: {action_id: action_id, resource_view: "index"}

      expect(response.body).to include "view=index resource.view=index"
    end

    it "derives the view from the route when a hand-built link carries none" do
      get "/admin/resources/reviews/actions", params: {action_id: action_id}

      expect(response.body).to include "view=index resource.view=index"

      review = create(:review)

      get "/admin/resources/reviews/#{review.id}/actions", params: {action_id: action_id}

      expect(response.body).to include "view=show resource.view=show"
    end

    it "does not trust a view the route cannot back up" do
      # Without a record in the URL there is no show page to have come from, so a
      # claimed show origin cannot satisfy an `authorize` block on `view.show?`.
      get "/admin/resources/reviews/actions", params: {action_id: action_id, resource_view: "show"}

      expect(response.body).to include "view=index resource.view=index"

      post "/admin/resources/reviews/actions",
        params: {action_id: action_id, resource_view: "show", fields: {avo_resource_ids: "", probe_hidden: "x"}},
        headers: {"Accept" => "text/vnd.turbo-stream.html"}

      expect(flash[:success][:body]).to start_with "view=index resource.view=index"

      # The modal never runs on a form view, whatever the request says.
      review = create(:review)

      get "/admin/resources/reviews/#{review.id}/actions", params: {action_id: action_id, resource_view: "new"}

      expect(response.body).to include "view=show resource.view=show"
    end

    it "focuses the first input rather than a display-only field" do
      get "/admin/resources/reviews/actions", params: {action_id: action_id, resource_view: "index"}

      expect(response.body).to match(/<input(?=[^>]*name="fields\[probe_text\]")(?=[^>]*autofocus)[^>]*>/)
    end

    it "focuses the field that sets autofocus instead of the first input" do
      allow_any_instance_of(Avo::Actions::Test::ShowView).to receive(:fields) do |action|
        action.field :probe_text, as: :text
        action.field :probe_focus, as: :text, autofocus: true
      end

      get "/admin/resources/reviews/actions", params: {action_id: action_id, resource_view: "index"}

      expect(response.body.scan(/<input[^>]*autofocus[^>]*>/)).to contain_exactly(a_string_including('name="fields[probe_focus]"'))
    end

    it "focuses the first input when autofocus is set on a field that renders none" do
      allow_any_instance_of(Avo::Actions::Test::ShowView).to receive(:fields) do |action|
        action.field :probe_badge, as: :badge, autofocus: true
        action.field :probe_text, as: :text
      end

      get "/admin/resources/reviews/actions", params: {action_id: action_id, resource_view: "index"}

      expect(response.body.scan(/<input[^>]*autofocus[^>]*>/)).to contain_exactly(a_string_including('name="fields[probe_text]"'))
    end

    it "decides autofocus with the form's view, as the field renders" do
      allow_any_instance_of(Avo::Actions::Test::ShowView).to receive(:fields) do |action|
        action.field :probe_text, as: :text
        action.field :probe_focus, as: :text, autofocus: -> { view.new? }
      end

      get "/admin/resources/reviews/actions", params: {action_id: action_id, resource_view: "index"}

      expect(response.body.scan(/<input[^>]*autofocus[^>]*>/)).to contain_exactly(a_string_including('name="fields[probe_focus]"'))
    end
  end

  # avo-hq/avo#2670
  it "writes a required field's error in the app's locale" do
    allow_any_instance_of(Avo::Actions::Test::ShowView).to receive(:fields) do |action|
      action.field :probe_text, as: :text, required: true
    end
    allow(Avo.configuration).to receive(:default_locale).and_return(:ro)

    get "/admin/resources/reviews/actions", params: {action_id: "Avo::Actions::Test::ShowView", resource_view: "index"}

    expect(response).to have_http_status(:ok)
    expect(response.body).to include "Probe text nu poate fi gol"
  end

  # avo-hq/avo#3165
  describe "the parent of an association panel" do
    let(:action_id) { "Avo::Actions::Test::ShowParent" }
    let(:team) { create :team }
    let!(:review) { create :review, reviewable: team }
    let(:via_team) { {via_resource_class: "Avo::Resources::Team", via_record_id: team.to_param, via_related_name: "reviews"} }

    def run_action(**params)
      post "/admin/resources/reviews/actions",
        params: {action_id: action_id, resource_view: "index", fields: {avo_resource_ids: review.to_param}, **params},
        headers: {"Accept" => "text/vnd.turbo-stream.html"}
    end

    def query_of(url)
      Rack::Utils.parse_nested_query(URI.parse(url).query)
    end

    it "links the panel's actions with the parent" do
      get "/admin/resources/teams/#{team.to_param}/reviews?turbo_frame=has_many_field_show_reviews"

      links = Nokogiri::HTML(response.body).css("a[data-action-name='Show parent']")

      expect(links).to be_present
      links.each do |link|
        expect(query_of(link["href"])).to include("via_resource_class" => "Avo::Resources::Team", "via_record_id" => team.to_param, "via_related_name" => "reviews")
      end
    end

    it "links the actions without a parent outside a panel" do
      get "/admin/resources/reviews"

      link = Nokogiri::HTML(response.body).at_css("a[data-action-name='Show parent']")

      expect(query_of(link["href"]).keys).not_to include("via_resource_class", "via_record_id")
    end

    it "hands the parent to the modal's blocks and fields" do
      get "/admin/resources/reviews/actions", params: {action_id: action_id, resource_view: "index", **via_team}

      expect(response.body).to include "parent=Avo::Resources::Team #{team.to_param}"
      expect(Nokogiri::HTML(response.body).at_css("input[name='fields[parent_name]']")["value"]).to eq team.name
    end

    it "keeps the parent on the modal's form" do
      get "/admin/resources/reviews/actions", params: {action_id: action_id, resource_view: "index", **via_team}

      form = Nokogiri::HTML(response.body).at_css("form[action*='/actions']")

      expect(query_of(form["action"])).to include(via_team.transform_keys(&:to_s))
    end

    it "hands the parent to handle" do
      run_action(**via_team)

      expect(flash[:success][:body]).to eq "parent=Avo::Resources::Team #{team.to_param}"
    end

    it "hands the parent on to the action it navigates to" do
      allow_any_instance_of(Avo::Actions::Test::ShowParent).to receive(:handle) do |action|
        action.navigate_to_action(Avo::Actions::Test::ShowView)
      end

      run_action(**via_team)

      stream = Nokogiri::HTML(response.body).at_css("turbo-stream[action='turbo_frame_set_src']")

      expect(query_of(stream["src"])).to include("action_id" => "Avo::Actions::Test::ShowView", **via_team.transform_keys(&:to_s))
    end

    it "hands the parent to an action started from an array panel" do
      course = create :course
      allow_any_instance_of(Avo::Resources::Attendee).to receive(:actions) do |resource|
        resource.action Avo::Actions::Test::ShowParent
      end

      get "/admin/resources/attendees/actions",
        params: {action_id: action_id, resource_view: "index", via_resource_class: "Avo::Resources::Course", via_record_id: course.to_param, via_related_name: "attendees"}

      expect(response.body).to include "parent=Avo::Resources::Course #{course.to_param}"
    end

    it "runs without a parent when none is named" do
      run_action

      expect(flash[:success][:body]).to eq "no parent"
    end

    it "refuses a parent association that lists another resource" do
      expect { run_action(**via_team.merge(via_related_name: "team_members")) }.to raise_error ActiveRecord::RecordNotFound
    end

    it "refuses a parent field that is not an association panel" do
      expect { run_action(**via_team.merge(via_related_name: "name")) }.to raise_error ActiveRecord::RecordNotFound
    end

    it "refuses a parent resource that does not exist" do
      expect { run_action(**via_team.merge(via_resource_class: "Avo::Resources::Missing")) }.to raise_error ActiveRecord::RecordNotFound
    end

    describe "with authorization" do
      before do
        allow(Avo.configuration).to receive(:authorization_enabled?).and_return(true)
        allow_any_instance_of(Avo::Services::AuthorizationService).to receive(:has_method?).and_return(true)
      end

      # Stands in for a policy client that denies `method` on the team only.
      def deny_on_team(method)
        allow_any_instance_of(Avo::Services::AuthorizationService).to receive(:authorize_action).and_wrap_original do |original, action, *args, **kwargs|
          if action.to_sym == method && (kwargs[:record] || original.receiver.record) == team
            next false if kwargs[:raise_exception] == false

            raise Avo::NotAuthorizedError
          end

          original.call(action, *args, **kwargs)
        end
      end

      it "runs when the policy allows the panel" do
        run_action(**via_team)

        expect(flash[:success][:body]).to eq "parent=Avo::Resources::Team #{team.to_param}"
      end

      it "refuses when the parent's view_<association>? denies it" do
        deny_on_team(:view_reviews?)

        run_action(**via_team)

        expect(response).to have_http_status :forbidden
      end

      it "refuses when the parent's act_on_<association>? denies it" do
        deny_on_team(:act_on_reviews?)

        run_action(**via_team)

        expect(response).to have_http_status :forbidden
      end
    end
  end

  it "refuses arguments it can not decrypt" do
    get "/admin/resources/users/actions/Avo::Actions::Test::DoNothing", params: {arguments: "garbage"}

    expect(response).to have_http_status(:bad_request)
  end
end
