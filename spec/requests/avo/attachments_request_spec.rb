require "rails_helper"

RSpec.describe "Attachments", type: :request do
  include ActionDispatch::TestProcess

  let(:admin_user) do
    User.create!(
      first_name: "Admin",
      last_name: "User",
      email: "admin@example.com",
      password: "password",
      roles: {"admin" => true}
    )
  end

  let(:post_record) do
    Post.create!(name: "Hello", body: "World", user: admin_user)
  end

  def build_upload(content:, original_filename:, content_type:)
    tmp = Tempfile.new(["upload", File.extname(original_filename)])
    tmp.binmode
    tmp.write(content)
    tmp.rewind

    Rack::Test::UploadedFile.new(tmp.path, content_type, original_filename: original_filename)
  end

  it "denies has_one_attached upload when upload_cover? is false" do
    sign_in admin_user

    post_record.cover.attach(
      io: StringIO.new("old"),
      filename: "old.txt",
      content_type: "text/plain"
    )

    allow_any_instance_of(Avo::Services::AuthorizationService)
      .to receive(:authorize_action)
      .with("upload_cover?", record: post_record, raise_exception: false)
      .and_return(false)

    upload = build_upload(content: "new", original_filename: "new.txt", content_type: "text/plain")
    old_blob_id = post_record.reload.cover.blob_id
    old_checksum = post_record.cover.blob.checksum

    expect {
      post "/admin/avo_api/resources/posts/#{post_record.to_param}/attachments",
        params: {file: upload, filename: "new.txt", attachment_key: "cover"},
        headers: {"ACCEPT" => "application/json"}
    }.not_to change { ActiveStorage::Blob.count }

    post_record.reload
    expect(post_record.cover).to be_attached
    expect(post_record.cover.blob_id).to eq(old_blob_id)
    expect(post_record.cover.blob.checksum).to eq(old_checksum)

    expect(response).to have_http_status(:forbidden)
  end

  it "denies has_many_attached upload when upload_attachments? is false" do
    sign_in admin_user

    allow_any_instance_of(Avo::Services::AuthorizationService)
      .to receive(:authorize_action)
      .with("upload_attachments?", record: post_record, raise_exception: false)
      .and_return(false)

    upload = build_upload(content: "one", original_filename: "one.txt", content_type: "text/plain")

    expect {
      post "/admin/avo_api/resources/posts/#{post_record.to_param}/attachments",
        params: {file: upload, filename: "one.txt", attachment_key: "attachments"},
        headers: {"ACCEPT" => "application/json"}
    }.not_to change { ActiveStorage::Blob.count }

    expect(post_record.reload.attachments.count).to eq(0)
    expect(response).to have_http_status(:forbidden)
  end

  it "denies key/Trix-style upload when no attachment association is resolved" do
    sign_in admin_user

    allow_any_instance_of(Avo::Services::AuthorizationService)
      .to receive(:authorize_action)
      .with("update?", record: post_record, raise_exception: false)
      .and_return(false)

    upload = build_upload(content: "trix", original_filename: "trix.txt", content_type: "text/plain")

    expect {
      post "/admin/avo_api/resources/posts/#{post_record.to_param}/attachments",
        params: {file: upload, filename: "trix.txt", attachment_key: "missing_field", key: "trixKey"},
        headers: {"ACCEPT" => "application/json"}
    }.not_to change { ActiveStorage::Blob.count }

    expect(response).to have_http_status(:forbidden)
  end

  describe "an upload for a field the Edit form disables or hides" do
    before { sign_in admin_user }

    after { Avo::Resources::Post.restore_items_from_backup }

    def upload_as(attachment_key)
      upload = build_upload(content: "new", original_filename: "new.txt", content_type: "text/plain")

      post "/admin/avo_api/resources/posts/#{post_record.to_param}/attachments",
        params: {file: upload, filename: "new.txt", attachment_key:},
        headers: {"ACCEPT" => "application/json"}
    end

    # Sends what the editor's script sends, from the values the page drew on the editor
    def upload_from(editor, record_param: editor["data-trix-field-resource-id-value"],
      attachment_key: editor["data-trix-field-attachment-key-value"], token: editor["data-trix-field-upload-token-value"])
      post "/admin/avo_api/resources/#{editor["data-trix-field-resource-name-value"]}/#{record_param}/attachments",
        params: {file: build_upload(content: "png", original_filename: "photo.png", content_type: "image/png"),
                 filename: "photo.png", attachment_key:, upload_token: token},
        headers: {"ACCEPT" => "application/json"}
    end

    it "is refused on a file field, under the attachment the field writes" do
      Avo::Resources::Post.with_temporary_items { field :hero, as: :file, for_attribute: :cover, disabled: -> { view.edit? } }

      upload_as "cover"

      expect(response).to have_http_status(:forbidden)
      expect(post_record.reload.cover).not_to be_attached
    end

    it "is refused on a file field that shares its id with a field of another type" do
      Avo::Resources::Post.with_temporary_items do
        field :cover, as: :file, disabled: true
        field :cover, as: :external_image
      end

      upload_as "cover"

      expect(response).to have_http_status(:forbidden)
      expect(post_record.reload.cover).not_to be_attached
    end

    it "is refused on the attachments of a Trix field" do
      Avo::Resources::Post.with_temporary_items { field :body, as: :trix, attachment_key: :attachments, disabled: true }

      upload_as "attachments"

      expect(response).to have_http_status(:forbidden)
      expect(post_record.reload.attachments).not_to be_attached
    end

    it "is refused on a file field the Edit form does not show, hidden on its own or with its panel" do
      Avo::Resources::Post.with_temporary_items do
        field :name
        field :cover, as: :file, only_on: :show
        panel title: "Never shown", visible: -> { false } do
          field :audio, as: :file
        end
      end

      upload_as "cover"
      expect(response).to have_http_status(:forbidden)
      upload_as "audio"
      expect(response).to have_http_status(:forbidden)

      expect(post_record.reload.cover).not_to be_attached
      expect(post_record.audio).not_to be_attached
    end

    it "is accepted through an enabled Trix field, whatever other fields over its attachments are disabled" do
      Avo::Resources::Post.with_temporary_items do
        field :body, as: :trix, attachment_key: :attachments
        field :name, as: :trix, attachment_key: :attachments, disabled: true
        field :attachments, as: :files, disabled: true
      end

      upload_as "attachments"

      expect(response).to have_http_status(:ok)
      expect(post_record.reload.attachments).to be_attached
    end

    it "is accepted from an action's editor with the proof it carries, for that record and attachment only" do
      Avo::Resources::Post.with_temporary_items { field :body, as: :trix, attachment_key: :attachments, hide_on: :forms }
      stub_const("Avo::Actions::Test::SendNote", Class.new(Avo::BaseAction) do
        def fields
          field :note, as: :trix, attachment_key: :attachments
        end
      end)
      allow_any_instance_of(Avo::Resources::Post).to receive(:actions) { |resource| resource.action Avo::Actions::Test::SendNote }
      other = Post.create!(name: "Other", body: "Post", user: admin_user)

      get "/admin/resources/posts/#{post_record.to_param}/actions?action_id=Avo::Actions::Test::SendNote"
      editor = Capybara.string(response.body).find("[data-controller='trix-field']", visible: :all)

      upload_from editor, token: nil
      expect(response).to have_http_status(:forbidden)
      upload_from editor, record_param: other.to_param
      expect(response).to have_http_status(:forbidden)
      upload_from editor, attachment_key: "cover"
      expect(response).to have_http_status(:forbidden)
      upload_from editor
      expect(response).to have_http_status(:ok)

      expect(post_record.reload.attachments).to be_attached
      expect(post_record.cover).not_to be_attached
      expect(other.attachments).not_to be_attached
    end
  end

  describe "Trix uploads into Action Text" do
    before { sign_in admin_user }

    def upload_to(path, file)
      post path, params: {file: file, filename: file.original_filename, key: "trixKey"}, headers: {"ACCEPT" => "application/json"}
    end

    it "accepts an upload from the New form, before the record exists" do
      upload = build_upload(content: "%PDF-1.4", original_filename: "report.pdf", content_type: "application/pdf")

      expect {
        upload_to "/admin/avo_api/resources/playgrounds/attachments", upload
      }.to change { ActiveStorage::Blob.count }.by(1)

      expect(response).to have_http_status(:ok)
    end

    it "denies an upload from the New form when create? is false" do
      allow_any_instance_of(Avo::Services::AuthorizationService)
        .to receive(:authorize_action)
        .with("create?", record: Playground, raise_exception: false)
        .and_return(false)

      upload = build_upload(content: "%PDF-1.4", original_filename: "report.pdf", content_type: "application/pdf")

      expect {
        upload_to "/admin/avo_api/resources/playgrounds/attachments", upload
      }.not_to change { ActiveStorage::Blob.count }

      expect(response).to have_http_status(:forbidden)
    end

    it "returns an sgid that renders the uploaded file on the show page" do
      playground = Playground.create!
      upload = Rack::Test::UploadedFile.new(Rails.root.join("public/apple-touch-icon.png"), "image/png")

      upload_to "/admin/avo_api/resources/playgrounds/#{playground.id}/attachments", upload
      sgid = response.parsed_body["sgid"]
      playground.update!(trix_content: %(<action-text-attachment sgid="#{sgid}"></action-text-attachment>))

      get "/admin/resources/playgrounds/#{playground.id}"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("/rails/active_storage/representations/")
    end
  end

  describe "DELETE destroy" do
    # The authorization check runs against the record named by `:id`, while the
    # attachment to destroy comes from `:attachment_id`. Nothing may allow the
    # second to point outside the first.
    let(:other_post) { Post.create!(name: "Other", body: "Post", user: admin_user) }

    def attach(record, name, content)
      record.public_send(name).attach(
        io: StringIO.new(content),
        filename: "#{content}.txt",
        content_type: "text/plain"
      )

      ActiveStorage::Attachment.find_by!(record: record, name: name)
    end

    def destroy_attachment(record, attachment_name, attachment_id)
      delete "/admin/resources/posts/#{record.to_param}/active_storage_attachments/#{attachment_name}/#{attachment_id}",
        headers: {"ACCEPT" => "text/vnd.turbo-stream.html"}
    end

    before { sign_in admin_user }

    it "does not destroy an attachment belonging to another record" do
      attach(post_record, :cover, "mine")
      victim = attach(other_post, :cover, "victim")

      expect {
        destroy_attachment(post_record, "cover", victim.id)
      }.not_to change { ActiveStorage::Attachment.exists?(victim.id) }.from(true)

      expect(other_post.reload.cover).to be_attached
    end

    it "does not destroy an attachment belonging to another model" do
      attach(post_record, :cover, "mine")

      project = create(:project)
      victim = attach(project, :files, "victim")

      expect {
        destroy_attachment(post_record, "cover", victim.id)
      }.not_to change { ActiveStorage::Attachment.exists?(victim.id) }.from(true)

      expect(project.reload.files).to be_attached
    end

    it "does not destroy an attachment from another field on the same record" do
      attach(post_record, :cover, "mine")
      victim = attach(post_record, :audio, "victim")

      expect {
        destroy_attachment(post_record, "cover", victim.id)
      }.not_to change { ActiveStorage::Attachment.exists?(victim.id) }.from(true)

      expect(post_record.reload.audio).to be_attached
    end

    it "does not destroy anything when the attachment name is not an attachment on the record" do
      mine = attach(post_record, :cover, "mine")

      expect {
        destroy_attachment(post_record, "not_an_attachment", mine.id)
      }.not_to change { ActiveStorage::Attachment.exists?(mine.id) }.from(true)
    end

    it "destroys the attachment when it belongs to the record and the named association" do
      mine = attach(post_record, :cover, "mine")

      expect {
        destroy_attachment(post_record, "cover", mine.id)
      }.to change { ActiveStorage::Attachment.exists?(mine.id) }.from(true).to(false)

      expect(post_record.reload.cover).not_to be_attached
    end

    it "destroys nothing for a field the Edit form disables, though the Show page declares it again" do
      Avo::Resources::Post.with_temporary_items do
        field :name
        field :cover, as: :file, only_on: :show
        field :cover, as: :file, only_on: :edit, disabled: true
      end
      mine = attach(post_record, :cover, "mine")

      destroy_attachment(post_record, "cover", mine.id)

      expect(post_record.reload.cover).to be_attached
    end

    it "destroys nothing for a field the Edit form disables, whatever a Trix field uploads to it" do
      Avo::Resources::Post.with_temporary_items do
        field :body, as: :trix, attachment_key: :attachments
        field :attachments, as: :files, disabled: true
      end
      mine = attach(post_record, :attachments, "mine")

      expect {
        destroy_attachment(post_record, "attachments", mine.id)
      }.not_to change { ActiveStorage::Attachment.exists?(mine.id) }.from(true)
    ensure
      Avo::Resources::Post.restore_items_from_backup
    end

    it "destroys nothing for the attachments of a Trix field the Edit form disables" do
      Avo::Resources::Post.with_temporary_items { field :body, as: :trix, attachment_key: :attachments, disabled: true }
      mine = attach(post_record, :attachments, "mine")

      expect {
        destroy_attachment(post_record, "attachments", mine.id)
      }.not_to change { ActiveStorage::Attachment.exists?(mine.id) }.from(true)
    ensure
      Avo::Resources::Post.restore_items_from_backup
    end

    it "offers no delete link on the Show page for a field the Edit form disables" do
      Avo::Resources::Post.with_temporary_items { field :cover, as: :file, disabled: -> { view.edit? } }
      mine = attach(post_record, :cover, "mine")

      get "/admin/resources/posts/#{post_record.to_param}"

      expect(response.body).to include("mine.txt")
      expect(response.body).not_to include("active_storage_attachments/cover/#{mine.id}")
    ensure
      Avo::Resources::Post.restore_items_from_backup
    end

    it "destroys a file through the delete button of whichever page shows its field, under the attachment it writes" do
      Avo::Resources::Post.with_temporary_items do
        field :name
        field :hero, as: :file, for_attribute: :cover, only_on: :show
        field :audio, as: :file, only_on: :edit
      end
      cover = attach(post_record, :cover, "cover")
      audio = attach(post_record, :audio, "audio")

      get "/admin/resources/posts/#{post_record.to_param}"
      expect(response.body).to include("active_storage_attachments/cover/#{cover.id}")
      get "/admin/resources/posts/#{post_record.to_param}/edit"
      expect(response.body).to include("active_storage_attachments/audio/#{audio.id}")

      destroy_attachment(post_record, "cover", cover.id)
      destroy_attachment(post_record, "audio", audio.id)

      expect(post_record.reload.cover).not_to be_attached
      expect(post_record.audio).not_to be_attached
    ensure
      Avo::Resources::Post.restore_items_from_backup
    end

    it "destroys nothing for a file field no page shows, hidden on its own or with its panel" do
      Avo::Resources::Post.with_temporary_items do
        field :name
        field :cover, as: :file, hide_on: [:show, :edit]
        panel title: "Never shown", visible: -> { false } do
          field :audio, as: :file
        end
      end
      cover = attach(post_record, :cover, "cover")
      audio = attach(post_record, :audio, "audio")

      destroy_attachment(post_record, "cover", cover.id)
      destroy_attachment(post_record, "audio", audio.id)

      expect(post_record.reload.cover).to be_attached
      expect(post_record.audio).to be_attached
    ensure
      Avo::Resources::Post.restore_items_from_backup
    end

    it "does not destroy the attachment when the delete policy denies it" do
      mine = attach(post_record, :cover, "mine")

      allow_any_instance_of(Avo::Services::AuthorizationService)
        .to receive(:authorize_action)
        .with("delete_cover?", record: post_record, raise_exception: false)
        .and_return(false)

      expect {
        destroy_attachment(post_record, "cover", mine.id)
      }.not_to change { ActiveStorage::Attachment.exists?(mine.id) }.from(true)
    end
  end
  it "answers an upload without a file as a bad request" do
    sign_in admin_user

    expect {
      post "/admin/avo_api/resources/posts/#{post_record.id}/attachments", params: {key: "abc", filename: "a.txt"}
    }.to raise_error(ActionController::ParameterMissing)
  end
end
