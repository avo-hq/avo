require "rails_helper"

RSpec.describe "A form save and the upload policy", type: :request do
  let(:admin_user) { create :user, roles: {admin: true} }

  before { login_as admin_user }

  def upload
    Rack::Test::UploadedFile.new(Rails.root.join("db", "seed_files", "dummy-file.txt"), "text/plain")
  end

  it "attaches the files when the upload policy allows them" do
    post_record = create :post
    project = create :project

    put "/admin/resources/posts/#{post_record.to_param}", params: {post: {audio: upload}}
    put "/admin/resources/projects/#{project.to_param}", params: {project: {files: [upload]}}

    expect(post_record.reload.audio).to be_attached
    expect(project.reload.files).to be_attached
  end

  describe "when the upload policy refuses the fields" do
    # This suite raises on a param strong params refuse. An app drops the param and saves the rest.
    around do |example|
      ActionController::Parameters.action_on_unpermitted_parameters = :log
      example.run
    ensure
      ActionController::Parameters.action_on_unpermitted_parameters = :raise
    end

    before do
      allow_any_instance_of(Avo::Services::AuthorizationService).to receive(:authorize_action).and_wrap_original do |original, action, *args, **kwargs|
        next false if action.to_s.start_with?("upload_")

        original.call(action, *args, **kwargs)
      end
    end

    it "does not attach them on update" do
      post_record = create :post
      project = create :project

      put "/admin/resources/posts/#{post_record.to_param}", params: {post: {name: "Renamed post", audio: upload}}
      put "/admin/resources/projects/#{project.to_param}", params: {project: {name: "Renamed project", files: [upload]}}

      expect(post_record.reload).to have_attributes(name: "Renamed post")
      expect(post_record.audio).not_to be_attached
      expect(project.reload).to have_attributes(name: "Renamed project")
      expect(project.files).not_to be_attached
    end

    it "does not attach them on create" do
      post "/admin/resources/posts", params: {post: {name: "New post", audio: upload}}
      post "/admin/resources/projects", params: {project: {name: "New project", users_required: 15, files: [upload]}}

      expect(Post.find_by!(name: "New post").audio).not_to be_attached
      expect(Project.find_by!(name: "New project").files).not_to be_attached
    end
  end
end

RSpec.describe "An action's file field and the upload policy", type: :request do
  let(:admin_user) { create :user, roles: {admin: true} }
  let(:fish) { create :fish }

  before do
    login_as admin_user

    stub_const("Avo::Actions::Test::ReceiveDocument", Class.new(Avo::BaseAction) do
      def fields
        field :document, as: :file
      end

      def handle(fields:, **)
        succeed "document=#{fields[:document]&.original_filename}"
      end
    end)
    allow_any_instance_of(Avo::Resources::Fish).to receive(:actions) { |resource| resource.action Avo::Actions::Test::ReceiveDocument }
  end

  def run_action
    post "/admin/resources/fish/#{fish.to_param}/actions",
      params: {
        action_id: "Avo::Actions::Test::ReceiveDocument",
        fields: {
          avo_resource_ids: fish.to_param,
          document: Rack::Test::UploadedFile.new(Rails.root.join("db", "seed_files", "dummy-file.txt"), "text/plain")
        }
      },
      headers: {"Accept" => "text/vnd.turbo-stream.html"}
  end

  it "hands the action the file when the upload policy allows it" do
    run_action

    expect(flash[:success][:body]).to eq "document=dummy-file.txt"
  end

  it "keeps the file from the action when the upload policy refuses it for the record" do
    allow_any_instance_of(Avo::Services::AuthorizationService).to receive(:authorize_action).and_wrap_original do |original, action, *args, **kwargs|
      next false if action.to_s == "upload_document?" && kwargs[:record] == fish

      original.call(action, *args, **kwargs)
    end

    run_action

    expect(flash[:success][:body]).to eq "document="
  end
end
