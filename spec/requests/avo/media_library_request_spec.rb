require "rails_helper"

RSpec.describe "Media library", type: :request do
  let(:admin_user) { create :user, roles: {admin: true} }

  before { login_as admin_user }

  def create_blob(filename: "hello.txt")
    ActiveStorage::Blob.create_and_upload!(
      io: StringIO.new("hello"),
      filename: filename,
      content_type: "text/plain"
    )
  end

  # `raise_404` raises rather than rendering, the same way a disabled media
  # library already does; Rails turns it into a 404 in production.
  def expect_refused
    expect { yield }.to raise_error(ActionController::RoutingError)
  end

  it "opens a file whose record is gone, or whose record's class the app has removed" do
    gone, removed = create_list(:post, 2)
    blob = create_blob(filename: "legacy.txt")
    [gone, removed].each { |post| post.cover_photo.attach(blob) }
    removed.cover_photo_attachment.update_columns(record_type: "RemovedModel")
    gone.delete

    get "/admin/media-library/#{blob.id}"

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Post ##{gone.id}", "RemovedModel ##{removed.id}")
  end

  it "renders a file in another locale with its own labels" do
    get "/admin/media-library/#{create_blob.id}", params: {force_locale: "fr"}

    expect(response).to have_http_status(:ok)
    expect(response.body).to include(I18n.t("avo.download", locale: :fr))
    expect(response.body).not_to include("Media Library")
  end

  describe "with an authorization client" do
    let(:other_user) { create :user }
    let(:own_post) { create :post, user: admin_user, name: "Mine" }
    let(:their_post) { create :post, user: other_user, name: "Theirs" }
    let(:refused) { [] }

    before do
      allow(Avo.configuration).to receive(:authorization_enabled?).and_return(true)
      allow_any_instance_of(Avo::Services::AuthorizationService).to receive(:apply_policy) do |service, query|
        query = query.all
        case query.klass.name
        # Ordered and distinct, as a scope that joins often is.
        when "Post" then query.where(user_id: service.user.id).order(:created_at).distinct
        when "Event", "Sibling" then query.where.not(name: "Private")
        else query
        end
      end
      allow_any_instance_of(Avo::Services::AuthorizationService).to receive(:authorize_action) do |_service, action, **|
        refused.exclude?(action.to_s.delete_suffix("?").to_sym)
      end
    end

    def attached_to(post, filename)
      create_blob(filename: filename).tap { |blob| post.cover_photo.attach(blob) }
    end

    def embedded_in(event_name, filename)
      create_blob(filename: filename).tap do |blob|
        create :event, name: event_name, body: %(<action-text-attachment sgid="#{blob.attachable_sgid}"></action-text-attachment>)
      end
    end

    def listed_ids = Capybara.string(response.body).all("a[id^=blob_]").map { |card| card[:id] }

    def dom_ids(blobs) = blobs.map { |blob| ActionView::RecordIdentifier.dom_id(blob) }

    it "lists unattached files and the files of records inside the user's policy scope, embeds included" do
      listed = [create_blob(filename: "unattached.txt"), attached_to(own_post, "mine.txt"), embedded_in("Public", "embed.txt")]
      # A page of newer files the user can't see, which must not push the others off the first page.
      their_post.attachments.attach(Array.new(24) { create_blob(filename: "theirs.txt") })
      embedded_in("Private", "private-embed.txt")
      # No policy speaks for a file whose record is gone, or whose model's name is now a module.
      attached_to(create(:post, user: admin_user), "gone.txt").attachments.first.record.delete
      attached_to(own_post, "module.txt").attachments.first.update_columns(record_type: "Kernel")

      get "/admin/media-library"

      expect(listed_ids).to match_array(dom_ids(listed))
    end

    # Apps that mix numeric and uuid keys do, and Postgres refuses to compare the column with a numeric key in a subquery.
    context "when attachments store the record id as a string" do
      before do
        ActiveStorage::Attachment.connection.change_column :active_storage_attachments, :record_id, :string
        forget_record_id_type
      end

      # The example's transaction puts the column back. What was cached for a string has to go after it.
      after(:context) { forget_record_id_type }

      def forget_record_id_type
        ActiveStorage::Attachment.connection.clear_cache!
        ActiveStorage::Attachment.reset_column_information
      end

      it "lists the same files" do
        listed = [attached_to(own_post, "mine.txt"), embedded_in("Public", "embed.txt")]
        attached_to(their_post, "theirs.txt")

        get "/admin/media-library"

        expect(listed_ids).to match_array(dom_ids(listed))
      end
    end

    it "follows the subclass's resource for a file of an inherited model with no resource for its base class" do
      allow_any_instance_of(Avo::Resources::ResourceManager).to receive(:valid_resources)
        .and_wrap_original { |original| original.call.without(Avo::Resources::Person) }
      shown, hidden = %w[Public Private].map do |name|
        create_blob(filename: "#{name}.txt").tap do |blob|
          ActiveStorage::Attachment.create!(name: "photo", record: Sibling.create!(name: name), blob: blob)
        end
      end

      get "/admin/media-library"

      expect(listed_ids).to eq(dom_ids([shown]))

      get "/admin/media-library/#{shown.id}"

      expect(response).to have_http_status(:ok)
      expect_refused { get "/admin/media-library/#{hidden.id}" }
    end

    it "refuses to open a file when no record it is attached to lets the user see it" do
      blob = attached_to(their_post, "theirs.txt")

      expect_refused { get "/admin/media-library/#{blob.id}" }
    end

    it "opens a file one of its records lets the user see, and names only that record" do
      blob = attached_to(own_post, "both.txt")
      their_post.cover_photo.attach(blob)

      get "/admin/media-library/#{blob.id}"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("/admin/resources/posts/#{own_post.to_param}")
      expect(response.body).to include("A record you can't open")
      expect(response.body).not_to include("/admin/resources/posts/#{their_post.to_param}")
    end

    it "refuses to rename a file that a record the user can't see also holds" do
      blob = attached_to(own_post, "original.txt")
      their_post.cover_photo.attach(blob)

      patch "/admin/media-library/#{blob.id}", params: {blob: {filename: "renamed.txt"}}

      expect(blob.reload.filename.to_s).to eq("original.txt")
    end

    context "when a record refuses the download of its file" do
      # An embed has no download rule, so refusing one for it changes nothing.
      let(:refused) { [:download_cover_photo, :download_embeds] }

      it "neither lists nor opens the file, and still lists an embed" do
        blob = attached_to(own_post, "mine.txt")
        embed = embedded_in("Public", "embed.txt")

        get "/admin/media-library"

        expect(listed_ids).to eq(dom_ids([embed]))
        expect_refused { get "/admin/media-library/#{blob.id}" }
      end
    end

    context "when a record refuses update" do
      let(:refused) { [:update] }

      it "refuses to rename a file attached to it" do
        blob = attached_to(own_post, "original.txt")

        patch "/admin/media-library/#{blob.id}", params: {blob: {filename: "renamed.txt"}}

        expect(response).to redirect_to("/admin/media-library/#{blob.id}")
        expect(flash[:error]).to eq("You aren't allowed to change a file attached to a record you can't edit.")
        expect(blob.reload.filename.to_s).to eq("original.txt")
      end

      it "keeps a file embedded in its rich text" do
        blob = embedded_in("Public", "embed.txt")

        delete "/admin/media-library/#{blob.id}"

        expect(response).to redirect_to("/admin/media-library/#{blob.id}")
        expect(ActiveStorage::Blob.exists?(blob.id)).to be true
      end
    end

    context "when a record refuses to give up its file" do
      let(:refused) { [:delete_cover_photo] }

      it "keeps the file" do
        blob = attached_to(own_post, "cover.txt")

        delete "/admin/media-library/#{blob.id}"

        expect(response).to redirect_to("/admin/media-library/#{blob.id}")
        expect(own_post.reload.cover_photo).to be_attached
      end
    end
  end

  describe "access control" do
    # `visible` is the per-user gate for the whole feature. Before this was
    # enforced, a block returning false hid the sidebar item and left every
    # route reachable by URL to any authenticated Avo user.
    def with_visible(value)
      previous = Avo::MediaLibrary.configuration.visible
      Avo::MediaLibrary.configuration.visible = value
      yield
    ensure
      Avo::MediaLibrary.configuration.visible = previous
    end

    it "refuses to list blobs when the library is not visible to the user" do
      create_blob

      with_visible(-> { false }) do
        expect_refused { get "/admin/media-library" }
      end
    end

    it "refuses the attach picker when the library is not visible to the user" do
      create_blob

      with_visible(-> { false }) do
        expect_refused { get "/admin/attach-media" }
      end
    end

    it "refuses to show a blob when the library is not visible to the user" do
      blob = create_blob(filename: "secret.txt")

      with_visible(-> { false }) do
        expect_refused { get "/admin/media-library/#{blob.id}" }
      end
    end

    it "refuses to rename a blob when the library is not visible to the user" do
      blob = create_blob(filename: "original.txt")

      with_visible(-> { false }) do
        expect_refused { patch "/admin/media-library/#{blob.id}", params: {blob: {filename: "renamed.txt"}} }
      end

      expect(blob.reload.filename.to_s).to eq("original.txt")
    end

    it "refuses to destroy a blob when the library is not visible to the user" do
      blob = create_blob

      with_visible(-> { false }) do
        expect {
          expect_refused { delete "/admin/media-library/#{blob.id}" }
        }.not_to change { ActiveStorage::Blob.exists?(blob.id) }.from(true)
      end
    end

    it "evaluates the block per request against the current user" do
      create_blob

      # False for anyone signed in -- proves the block is both evaluated with
      # user context and actually enforced, not just consulted for the menu.
      with_visible(-> { Avo::Current.user.blank? }) do
        expect_refused { get "/admin/media-library" }
      end
    end

    it "still allows every action when the library is visible" do
      blob = create_blob(filename: "original.txt")

      with_visible(-> { true }) do
        get "/admin/media-library"
        expect(response).to have_http_status(:ok)

        get "/admin/media-library/#{blob.id}"
        expect(response).to have_http_status(:ok)

        patch "/admin/media-library/#{blob.id}", params: {blob: {filename: "renamed.txt"}}
        expect(blob.reload.filename.to_s).to eq("renamed.txt")

        expect {
          delete "/admin/media-library/#{blob.id}"
        }.to change { ActiveStorage::Blob.exists?(blob.id) }.from(true).to(false)
      end
    end
  end
end
