require "rails_helper"

RSpec.describe "A form save and the upload policy", type: :request do
  let(:admin_user) { create :user, roles: {admin: true} }

  before { login_as admin_user }

  def upload
    Rack::Test::UploadedFile.new(Rails.root.join("db", "seed_files", "dummy-file.txt"), "text/plain")
  end

  def file_params
    {file_attachment: upload, files_attachments: [upload]}
  end

  it "attaches the files when the upload policy allows them" do
    playground = Playground.create!

    put "/admin/resources/playgrounds/#{playground.to_param}", params: {playground: file_params}

    playground.reload
    expect(playground.file_attachment).to be_attached
    expect(playground.files_attachments).to be_attached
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
      playground = Playground.create!

      put "/admin/resources/playgrounds/#{playground.to_param}", params: {playground: {text_value: "Saved", **file_params}}

      playground.reload
      expect(playground.text_value).to eq "Saved"
      expect(playground.file_attachment).not_to be_attached
      expect(playground.files_attachments).not_to be_attached
    end

    it "does not attach them on create" do
      post "/admin/resources/playgrounds", params: {playground: {text_value: "Created", **file_params}}

      playground = Playground.find_by!(text_value: "Created")
      expect(playground.file_attachment).not_to be_attached
      expect(playground.files_attachments).not_to be_attached
    end
  end
end
