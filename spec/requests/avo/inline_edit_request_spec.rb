require "rails_helper"

# avo-hq/avo#1112
RSpec.describe "Inline edit", type: :request do
  let(:admin_user) { create :user, roles: {admin: true} }
  let!(:project) { create :project, name: "Apollo", stage: "Idea", country: "RO", users_required: 20 }
  let(:page) { Capybara.string(response.body) }

  before do
    login_as admin_user
    allow_any_instance_of(Avo::Resources::Project).to receive(:inline_edit).and_return(true)
    allow_any_instance_of(Avo::Resources::Post).to receive(:inline_edit).and_return(true)
  end

  def edit_cell(field, path: "/admin/resources/projects/#{project.to_param}", **inline_edit)
    get "#{path}/edit", params: {inline_edit: {field: field, **inline_edit}, view_type: :table}, headers: {"Turbo-Frame" => "inline_edit"}
  end

  def save_cell(field, params, path: "/admin/resources/projects/#{project.to_param}", **inline_edit)
    query = {inline_edit: {field: field, **inline_edit}, view_type: :table}.to_query

    patch "#{path}?#{query}", params: params, headers: {"Turbo-Frame" => "inline_edit", "Accept" => "text/vnd.turbo-stream.html, text/html"}
  end

  def pencils(record = project)
    page.all("tr[data-record-id='#{record.to_param}'] td:has(.inline-edit-cell__trigger)").map { |cell| cell["data-field-id"] }
  end

  describe "which cells get the pencil" do
    it "gives none until the resource or the app turns inline editing on" do
      allow_any_instance_of(Avo::Resources::Project).to receive(:inline_edit).and_return(nil)
      get "/admin/resources/projects"
      expect(pencils).to be_empty

      allow(Avo.configuration).to receive(:inline_edit).and_return(true)
      get "/admin/resources/projects"
      expect(Capybara.string(response.body)).to have_css(".inline-edit-cell__trigger")
    end

    it "gives one to every cell the edit form can change, and none to the ID" do
      get "/admin/resources/projects"

      expect(pencils).to include("user", "status", "name", "stage", "country", "users_required", "started_at", "files")
      expect(pencils).not_to include("id")
    end

    it "leaves out fields the edit form cannot save, and opted-out ones" do
      Avo::Resources::Project.with_temporary_items do
        field :name, as: :text
        field :status, as: :text, inline_edit: false
        field :country, as: :text, readonly: true
        field :budget, as: :text, disabled: true
        field(:shout, as: :text) { record.name.upcase }
        field :persisted?, as: :text # no setter
      end

      get "/admin/resources/projects"

      expect(pencils).to eq ["name"]
    ensure
      Avo::Resources::Project.restore_items_from_backup
    end

    it "reads the record in a field's readonly and disabled blocks" do
      create :project, name: "Locked"
      Avo::Resources::Project.with_temporary_items do
        field :name, as: :text, readonly: -> { record.name == "Locked" }
        field :country, as: :text, disabled: -> { record.name == "Apollo" }
      end

      get "/admin/resources/projects"

      expect(pencils).to eq ["name"]
      expect(pencils(Project.find_by(name: "Locked"))).to eq ["country"]
    ensure
      Avo::Resources::Project.restore_items_from_backup
    end

    it "gives none on a record the user may not update" do
      locked = create :project, name: "Locked"
      allow_any_instance_of(Avo::Services::AuthorizationService).to receive(:authorize_action).and_wrap_original do |original, action, **args|
        next false if action == :update && original.receiver.record == locked

        original.call(action, **args)
      end

      get "/admin/resources/projects"

      expect(pencils(locked)).to be_empty
      expect(pencils).to include("name")
    end

    it "gives none in a table on another record's page" do
      user = create :user
      user.projects << project

      get "/admin/resources/users/#{user.to_param}/projects?turbo_frame=has_and_belongs_to_many_field_show_projects"

      expect(response.body).to include("Apollo")
      expect(page).to have_no_css(".inline-edit-cell__trigger")
    end
  end

  describe "editing" do
    it "opens the input the edit form declares, even when the table shows the field as another type" do
      edit_cell :stage

      expect(page).to have_css("turbo-frame#inline_edit form")
      expect(page).to have_select("project[stage]", selected: "idea")
      expect(page).to have_no_field("project[name]")
    end

    it "answers 404 for a field the edit form would not save" do
      edit_cell :id
      expect(response).to have_http_status(:not_found)

      save_cell :id, {project: {id: 0}}
      expect(response).to have_http_status(:not_found)
    end

    it "saves only the field being edited, whatever else the request sends" do
      # Drops them as a host app does by default. The dummy app raises instead.
      allow(ActionController::Parameters).to receive(:action_on_unpermitted_parameters).and_return(false)

      # What avo-nested adds to a resource with nested forms.
      without_partial_double_verification do
        allow_any_instance_of(Avo::Resources::Project).to receive(:nested_params).and_return({comments_attributes: [:body]})
        allow_any_instance_of(Avo::Resources::Project).to receive(:fill_nested_records) do |_resource, record:, permitted_params:|
          raise "saved a nested record" if permitted_params.key?(:comments_attributes)
          record
        end
      end

      save_cell :name, {project: {name: "Gemini", stage: "Done", users_required: 99, comments_attributes: [{body: "Hi"}]}}

      expect(project.reload).to have_attributes(name: "Gemini", stage: "Idea", users_required: 20)
    end

    it "saves the value and sends back the row under the page's columns" do
      save_cell :stage, {project: {stage: "Done"}}, columns: ["Name", "Missing here", "Stage"], index: 3, checked: true

      expect(project.reload.stage).to eq "Done"
      row = Nokogiri::HTML.fragment(response.body).at_css("tr[id='avo/index/table_row_component_#{project.to_param}'][data-index='3']")
      cells = row.css("td").drop(1)
      expect(cells.map { |cell| cell["data-field-id"] }).to start_with("name", nil, "stage")
      expect(cells.third.text).to include("Done")
      expect(row.at_css("input[type='checkbox'][checked]")).to be_present
    end

    it "keeps the input open with the typed value and the error when the save is refused" do
      save_cell :name, {project: {name: ""}}

      expect(response).to have_http_status(422)
      expect(page).to have_field("project[name]", with: "")
      expect(page).to have_css(".field-wrapper__error", text: "Name can't be blank")
      expect(project.reload.name).to eq "Apollo"
    end

    it "shows an error that belongs to another attribute" do
      project.update_column(:name, "")

      save_cell :country, {project: {country: "FR"}}

      expect(response).to have_http_status(422)
      expect(page).to have_css(".inline-edit__errors", text: "Name can't be blank")
      expect(page).to have_select("project[country]", selected: "France")
    end

    it "saves through the field, so its update_using applies" do
      Avo::Resources::Project.with_temporary_items do
        field :name, as: :text, update_using: -> { value.upcase }
      end

      save_cell :name, {project: {name: "loud"}}

      expect(project.reload.name).to eq "LOUD"
    ensure
      Avo::Resources::Project.restore_items_from_backup
    end

    it "saves nothing for a user who may not update the record" do
      allow_any_instance_of(Avo::Services::AuthorizationService).to receive(:authorize_action).and_wrap_original do |original, action, **args|
        raise Avo::NotAuthorizedError if action == :update

        original.call(action, **args)
      end

      save_cell :name, {project: {name: "Hijacked"}}

      expect(project.reload.name).to eq "Apollo"
    end

    it "replaces the row the page knows when the edit changes the record's slug" do
      post_record = create :post, name: "Old name", user: admin_user
      old_param = post_record.to_param

      save_cell :name, {post: {name: "New name"}}, path: "/admin/resources/posts/#{old_param}"

      expect(page).to have_css("turbo-stream[action='replace'][target='avo/index/table_row_component_#{old_param}']", visible: :all)
      expect(response.body).to include("New name")
    end

    it "sends back the row of a record that comes from no database query" do
      allow_any_instance_of(Avo::Resources::Movie).to receive(:inline_edit).and_return(true)
      allow(Avo::Resources::Movie).to receive(:writable).and_return(true)
      allow_any_instance_of(Avo::Resources::Movie).to receive(:writable).and_return(true)
      allow_any_instance_of(Avo::Resources::Movie).to receive(:save_record).and_return(true)

      save_cell :name, {movie: {name: "Renamed"}}, path: "/admin/resources/movies/1"

      expect(page).to have_css("turbo-stream[action='replace'][target='avo/index/table_row_component_1']", visible: :all)
      expect(response.body).to include("Renamed")
    end

    it "removes the row when the resource's index query no longer returns the record" do
      allow(Avo::Resources::Project).to receive(:index_query).and_return(-> { query.where.not(stage: "Done") })

      save_cell :stage, {project: {stage: "Done"}}

      expect(project.reload.stage).to eq "Done"
      expect(page).to have_css("turbo-stream[action='remove'][target='avo/index/table_row_component_#{project.to_param}']", visible: :all)
    end

    it "asks for confirmation when the resource confirms its saves" do
      allow_any_instance_of(Avo::Resources::Project).to receive(:confirm_on_save).and_return(true)

      edit_cell :name

      expect(page).to have_css("form[data-turbo-confirm]")
    end

    it "saves nothing, without an error, when the input sends nothing" do
      save_cell :files, {}

      expect(response).to have_http_status(:ok)
      expect(project.reload.name).to eq "Apollo"
    end

    it "keeps the row's delete link returning to the list the admin is on" do
      patch "/admin/resources/projects/#{project.to_param}?inline_edit[field]=name",
        params: {project: {name: "Gemini"}},
        headers: {"Turbo-Frame" => "inline_edit", "Accept" => "text/vnd.turbo-stream.html", "Referer" => "http://www.example.com/admin/resources/projects?page=2"}

      expect(response.body).to include({referrer: "http://www.example.com/admin/resources/projects?page=2"}.to_query)
    end

    it "opens every editable cell's input" do
      get "/admin/resources/projects"

      pencils.each do |field|
        edit_cell field
        expect(response).to have_http_status(:ok), "#{field} answered #{response.status}"
      end
    end
  end

  # avo-hq/avo#3495
  describe "on the Show page" do
    let(:show_path) { "/admin/resources/projects/#{project.to_param}" }

    def show_pencils
      page.all("[data-field-id]:has(.inline-edit-cell__trigger)").map { |field| field["data-field-id"] }
    end

    it "gives a pencil to what the edit form can change, once inline editing is on" do
      get show_path
      expect(show_pencils).to include("user", "status", "name", "stage", "country", "description", "files", "meta")
      expect(show_pencils).not_to include("id")

      allow_any_instance_of(Avo::Resources::Project).to receive(:inline_edit).and_return(nil)
      get show_path
      expect(Capybara.string(response.body)).to have_no_css(".inline-edit-cell__trigger")
    end

    it "leaves out read-only and opted-out fields, in a sidebar and a lazily loaded tab too" do
      Avo::Resources::Project.with_temporary_items do
        panel do
          card { field :name, as: :text }
          sidebar do
            card do
              field :country, as: :text
              field :status, as: :text, inline_edit: false
            end
          end
        end
        tabs do
          tab(title: "First") { panel { card { field :budget, as: :text, readonly: true } } }
          tab(title: "Lazy", lazy_load: true) { panel { card { field :users_required, as: :number } } }
        end
      end

      get show_path
      expect(show_pencils).to eq ["name", "country"]

      lazy_tab = page.find("turbo-frame[src*='tab_turbo_frame']", visible: :all)["src"]
      get lazy_tab
      expect(Capybara.string(response.body)).to have_css("[data-field-id='users_required'] .inline-edit-cell__trigger")
    ensure
      Avo::Resources::Project.restore_items_from_backup
    end

    it "gives none to a user who may not update the record" do
      allow_any_instance_of(Avo::Services::AuthorizationService).to receive(:authorize_action).and_wrap_original do |original, action, **args|
        next false if action == :update

        original.call(action, **args)
      end

      get show_path

      expect(show_pencils).to be_empty
    end

    it "gives none in a has_one panel on another record's page, its lazily loaded tab included" do
      Avo::Resources::Post.with_temporary_items do
        panel { card { field :name, as: :text } }
        tabs { tab(title: "Lazy", lazy_load: true) { panel { card { field :name, as: :text } } } }
      end
      create :post, name: "Shown inside", user: admin_user

      get "/admin/resources/users/#{admin_user.to_param}/post/#{admin_user.reload.post.to_param}?turbo_frame=has_one_field_show_post&view=show"
      expect(response.body).to include("Shown inside")
      expect(page).to have_no_css(".inline-edit-cell__trigger")

      get page.find("turbo-frame[src*='tab_turbo_frame']", visible: :all)["src"]
      expect(response.body).to include("Shown inside")
      expect(Capybara.string(response.body)).to have_no_css(".inline-edit-cell__trigger")
    ensure
      Avo::Resources::Post.restore_items_from_backup
    end

    it "opens the whole field, label included, stacked as its row is" do
      edit_cell :name, view: :show
      expect(page).to have_css("turbo-frame#inline_edit .field-wrapper:not(.field-wrapper--stacked) .field-wrapper__label", text: "Name")

      edit_cell :name, view: :show, stacked: true
      expect(Capybara.string(response.body)).to have_css("turbo-frame#inline_edit .field-wrapper--stacked")
    end

    def saved_row(copy, place)
      Nokogiri::HTML.fragment(response.body).at_css("turbo-stream[action='replace'][targets*=\"copy='#{copy}']:#{place}(\"] .inline-edit-row")
    end

    it "answers a save with each of the field's rows, drawn as it was declared, and the record's new title" do
      Avo::Resources::Project.with_temporary_items do
        panel do
          card do
            field :name, as: :text, name: "Full"
            field :name, as: :text, name: "Short", format_using: -> { value.last(6) }
          end
          sidebar { card { field :name, as: :badge } }
        end
      end

      save_cell :name, {project: {name: "<b>Gemini"}}, view: :show, copy: 2, copies: 3, stacked: true

      expect(project.reload.name).to eq "<b>Gemini"
      expect(saved_row(0, "not").text).to include("Full", "<b>Gemini")
      expect(saved_row(1, "not").text).to include("Short", "Gemini")
      expect(saved_row(1, "not").text).not_to include("<b>")
      expect(saved_row(2, "is")[:class]).to include("field-wrapper--stacked")
      streams = Nokogiri::HTML.fragment(response.body)
      expect(streams.css("[autofocus]").map { |pencil| pencil.ancestors("turbo-stream").first[:targets] }).to match [include("copy='2']:is")]
      expect(streams.at_css("turbo-stream[targets*='inline-edit-title']").text.strip).to eq "<b>Gemini"
      expect(page).to have_css("turbo-stream[target='alerts']", visible: :all)
    ensure
      Avo::Resources::Project.restore_items_from_backup
    end

    it "sends back nothing from a copy of the field the page does not show" do
      Avo::Resources::Project.with_temporary_items do
        panel(visible: -> { false }) { card { field(:name, as: :text, format_using: -> { "SECRET #{value}" }) } }
        panel { card { field :name, as: :text } }
      end

      save_cell :name, {project: {name: "Gemini"}}, view: :show, copy: 1, copies: 2

      expect(response.body).not_to include("SECRET")
      expect(saved_row(1, "not").text).to include("Gemini")
    ensure
      Avo::Resources::Project.restore_items_from_backup
    end

    it "removes the row when the save leaves it no field to show" do
      Avo::Resources::Project.with_temporary_items do
        field :name, as: :text, visible: -> { resource.view.form? || resource.record.name != "Hidden" }
      end

      save_cell :name, {project: {name: "Hidden"}}, view: :show, copy: 0, copies: 1

      expect(page).to have_css("turbo-stream[action='remove'][targets*='name']", visible: :all)
    ensure
      Avo::Resources::Project.restore_items_from_backup
    end

    it "sends back the row of a record whose id is a number" do
      allow_any_instance_of(Avo::Resources::Movie).to receive(:inline_edit).and_return(true)
      allow(Avo::Resources::Movie).to receive(:writable).and_return(true)
      allow_any_instance_of(Avo::Resources::Movie).to receive(:writable).and_return(true)
      allow_any_instance_of(Avo::Resources::Movie).to receive(:save_record).and_return(true)

      save_cell :name, {movie: {name: "Renamed"}}, path: "/admin/resources/movies/1", view: :show, copy: 0, copies: 1

      expect(saved_row(0, "not").text).to include("Renamed")
    end

    it "loads the page again when the save changes how many times the field is declared" do
      Avo::Resources::Project.with_temporary_items do
        field :name, as: :badge if record&.name == "Gemini"
        field :name, as: :text
      end

      save_cell :name, {project: {name: "Gemini"}}, view: :show, copy: 0, copies: 1

      stream = page.find("turbo-stream[action='redirect_to']", visible: :all)
      expect(stream["url"]).to end_with("/admin/resources/projects/#{project.to_param}")
    ensure
      Avo::Resources::Project.restore_items_from_backup
    end

    it "goes to the record's new address when the edit changes its slug" do
      post_record = create :post, name: "Old name", user: admin_user

      save_cell :name, {post: {name: "New name"}}, path: "/admin/resources/posts/#{post_record.to_param}", view: :show

      stream = page.find("turbo-stream[action='redirect_to']", visible: :all)
      expect(stream["url"]).to end_with("/admin/resources/posts/#{post_record.reload.to_param}")
      expect(post_record.to_param).to include("new-name")
    end
  end
end
