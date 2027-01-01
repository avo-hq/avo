require "rails_helper"

RSpec.describe "Media library edit", type: :request do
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

  def create_image_blob(filename: "dummy-image.jpg")
    ActiveStorage::Blob.create_and_upload!(
      io: Avo::Engine.root.join("spec", "dummy", "db", "seed_files", "dummy-image.jpg").open,
      filename: filename,
      content_type: "image/jpeg"
    )
  end

  it "pre-fills the filename field so saving can't blank it" do
    blob = create_blob(filename: "report.pdf")

    get "/admin/media-library/#{blob.id}/edit"

    expect(response).to have_http_status(:ok)
    expect(response.body).to include('value="report.pdf"')
  end

  it "renders in a locale that has no long time format, with its own labels" do
    get "/admin/media-library/#{create_blob.id}/edit", params: {force_locale: "fr"}

    expect(response).to have_http_status(:ok)
    expect(response.body).to include(I18n.t("avo.download", locale: :fr), I18n.t("avo.created_at", locale: :fr))
    expect(response.body).not_to include("Media Library")
  end

  it "renders the edit page for an image blob with a blank filename instead of raising" do
    # Exact repro of blob #28: an image (so the preview reaches `.variant`)
    # whose filename was wiped, which 500'd on every representation url_for.
    blob = create_image_blob
    blob.update_column(:filename, "")

    get "/admin/media-library/#{blob.id}/edit"

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("media-library-details__preview-image")
    expect(response.body).to include("/rails/active_storage/representations/redirect/")
    expect(response.body).to include("attachment.jpg")
  end

  describe "text previews" do
    def create_text_blob(content, filename:, content_type:)
      ActiveStorage::Blob.create_and_upload!(io: StringIO.new(content), filename: filename, content_type: content_type, identify: false)
    end

    it "shows a text file's content, escaped" do
      blob = create_text_blob("# Title\n<script>alert(1)</script>", filename: "notes.md", content_type: "text/markdown")

      get "/admin/media-library/#{blob.id}/edit"

      expect(response.body).to include("media-library-details__preview-pre")
      expect(response.body).to include("# Title")
      expect(response.body).to include("&lt;script&gt;alert(1)&lt;/script&gt;")
      expect(response.body).not_to include("<script>alert(1)</script>")
    end

    it "shows a csv file as a table" do
      blob = create_text_blob("name,city\nAda,\"London, UK\"\n", filename: "people.csv", content_type: "text/csv")

      get "/admin/media-library/#{blob.id}/edit"

      expect(response.body).to include("media-library-details__preview-table")
      expect(response.body).to include("<th>name</th>")
      expect(response.body).to include("<td>London, UK</td>")
    end

    it "shows a csv file as raw text on request, with a way back to the table" do
      blob = create_text_blob("name,city\nAda,\"London, UK\"\n", filename: "people.csv", content_type: "text/csv")

      get "/admin/media-library/#{blob.id}/edit"
      expect(response.body).to include("/admin/media-library/#{blob.id}/edit?raw=1")

      get "/admin/media-library/#{blob.id}/edit?raw=1"

      expect(response.body).not_to include("media-library-details__preview-table")
      expect(response.body).to include("Ada,&quot;London, UK&quot;")
      expect(response.body).to include("View as table")
    end

    describe "csv paging" do
      # Multi-byte and quoted content, so a byte offset that was off by a
      # character or a quote would land mid-row and show up in the next page.
      let(:csv) { "name,city\nZoë,\"Cluj, RO\"\nrow-two,x\nrow-three,y\nrow-four,z\n" }
      let(:blob) { create_text_blob(csv, filename: "people.csv", content_type: "text/csv") }

      before { stub_const("Avo::ApplicationHelper::MEDIA_LIBRARY_CSV_PREVIEW_ROWS", 3) }

      it "shows the first page and links to the byte where the next row starts" do
        get "/admin/media-library/#{blob.id}/edit"

        expect(response.body).to include("<td>row-two</td>")
        expect(response.body).not_to include("row-three")
        expect(response.body).to include("/admin/media-library/#{blob.id}/rows?offset=#{csv.b.index("row-three")}")
      end

      it "streams the next page from that offset, and stops offering more at the end" do
        get "/admin/media-library/#{blob.id}/rows", params: {offset: csv.b.index("row-three")}, as: :turbo_stream

        expect(response.media_type).to eq("text/vnd.turbo-stream.html")
        expect(response.body).to include('action="append" target="media-library-csv-rows"')
        expect(response.body).to include("<td>row-three</td>")
        expect(response.body).to include("<td>row-four</td>")
        expect(response.body).not_to include("row-two")
        expect(response.body).to include('action="replace" target="media-library-csv-more"')
        expect(response.body).not_to include("Load more rows")
      end

      it "starts from the first row when the offset is not a number" do
        blob = ActiveStorage::Blob.create_and_upload!(io: StringIO.new("name\nfirst-row\n"), filename: "a.csv", content_type: "text/csv")

        get "/admin/media-library/#{blob.id}/rows", params: {offset: ["1"]}, as: :turbo_stream

        expect(response).to have_http_status(:ok)
        expect(response.body).to include "first-row"
      end

      it "does not offer more rows for a csv that fits in one page" do
        small = create_text_blob("name\nrow-one\n", filename: "small.csv", content_type: "text/csv")

        get "/admin/media-library/#{small.id}/edit"

        expect(response.body).to include("<td>row-one</td>")
        expect(response.body).not_to include("Load more rows")
      end

      it "picks a row up whole on the next page when a read ends inside its quoted field" do
        multiline = create_text_blob("name,note\nAda,\"line one\nline two\"\nBob,x\n", filename: "notes.csv", content_type: "text/csv")
        # 26 bytes ends the first read after "line one", inside Ada's quoted field.
        stub_const("Avo::ApplicationHelper::MEDIA_LIBRARY_TEXT_PREVIEW_BYTES", 26)

        get "/admin/media-library/#{multiline.id}/edit"

        expect(response.body).to include("<th>name</th>")
        expect(response.body).not_to include("line one")
        expect(response.body).to include("/admin/media-library/#{multiline.id}/rows?offset=10")

        get "/admin/media-library/#{multiline.id}/rows", params: {offset: 10}, as: :turbo_stream

        expect(response.body).to include("<td>line one\nline two</td>")
      end

      it "shrugs off an offset past the end of the file" do
        get "/admin/media-library/#{blob.id}/rows", params: {offset: 999_999}, as: :turbo_stream

        expect(response).to have_http_status(:ok)
        expect(response.body).not_to include("Load more rows")
      end
    end

    it "reads only the start of a large file and says so" do
      stub_const("Avo::ApplicationHelper::MEDIA_LIBRARY_TEXT_PREVIEW_BYTES", 10)
      blob = create_text_blob("first line\nsecond line\n", filename: "big.txt", content_type: "text/plain")

      get "/admin/media-library/#{blob.id}/edit"

      expect(response.body).to include("Preview limited to the first 10 Bytes")
      expect(response.body).to include("first line")
      expect(response.body).not_to include("second line")
    end

    it "falls back to the placeholder when the file is missing from storage" do
      blob = create_text_blob("hello", filename: "gone.txt", content_type: "text/plain")
      blob.service.delete(blob.key)

      get "/admin/media-library/#{blob.id}/edit"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("media-library-details__preview-placeholder")
    end
  end

  it "refuses to blank the filename on update (keeps the blob intact)" do
    blob = create_image_blob(filename: "keep.jpg")

    patch "/admin/media-library/#{blob.id}", params: {blob: {filename: "", metadata: {title: "T"}}}

    expect(response).to redirect_to("/admin/media-library/#{blob.id}/edit")
    expect(blob.reload.filename.to_s).to eq("keep.jpg")
  end

  it "preserves system metadata (width/height) when editing title/alt/description" do
    blob = create_image_blob(filename: "keep.jpg")
    blob.update_column(:metadata, {"identified" => true, "width" => 120, "height" => 80})

    patch "/admin/media-library/#{blob.id}", params: {blob: {filename: "keep.jpg", metadata: {title: "Hello"}}}

    blob.reload
    expect(blob.metadata["width"]).to eq(120)
    expect(blob.metadata["title"]).to eq("Hello")
  end

  it "allows metadata-only updates when filename is omitted" do
    blob = create_image_blob(filename: "keep.jpg")
    blob.update_column(:metadata, {"identified" => true, "width" => 120, "height" => 80})

    patch "/admin/media-library/#{blob.id}", params: {blob: {metadata: {title: "Hello"}}}

    expect(response).to redirect_to("/admin/media-library/#{blob.id}/edit")
    expect(flash[:error]).to be_nil

    blob.reload
    expect(blob.filename.to_s).to eq("keep.jpg")
    expect(blob.metadata["width"]).to eq(120)
    expect(blob.metadata["title"]).to eq("Hello")
  end

  describe "deleting a blob" do
    it "removes the file from storage along with the row" do
      blob = create_blob

      delete "/admin/media-library/#{blob.id}"

      expect(response).to redirect_to("/admin/media-library")
      expect(response).to have_http_status(:see_other)
      expect(ActiveStorage::Blob.exists?(blob.id)).to be false
      expect(blob.service.exist?(blob.key)).to be false
    end

    it "removes an attached file from every record, including one that is gone or has no resource" do
      blob = create_blob(filename: "cover.txt")
      kept, gone = create_list(:post, 2)
      kept.cover.attach(blob)
      gone.cover.attach(blob)
      gone.delete
      create :event, body: %(<action-text-attachment sgid="#{blob.attachable_sgid}"></action-text-attachment>)

      delete "/admin/media-library/#{blob.id}"

      expect(response).to redirect_to("/admin/media-library")
      expect(kept.reload.cover).not_to be_attached
      expect(ActiveStorage::Attachment.where(blob_id: blob.id)).to be_empty
      expect(ActiveStorage::Blob.exists?(blob.id)).to be false
      expect(blob.service.exist?(blob.key)).to be false
    end

    it "keeps the file on every record when one record's policy refuses removing it" do
      blob = create_blob(filename: "cover.txt")
      allowed, refused = create_list(:post, 2)
      allowed.cover.attach(blob)
      refused.cover.attach(blob)
      allow(Avo.configuration).to receive(:authorization_enabled?).and_return(true)
      allow_any_instance_of(Avo::Services::AuthorizationService).to receive(:authorize_action).and_call_original
      allow_any_instance_of(Avo::Services::AuthorizationService)
        .to receive(:authorize_action)
        .with("delete_cover?", record: refused, raise_exception: false)
        .and_return(false)

      delete "/admin/media-library/#{blob.id}"

      expect(response).to redirect_to("/admin/media-library/#{blob.id}/edit")
      expect([allowed.reload.cover, refused.reload.cover]).to all(be_attached)
      expect(blob.service.exist?(blob.key)).to be true
      follow_redirect!
      expect(response.body).to include(%(You aren't allowed to remove this file from Post "#{refused.name}".))
    end

    it "keeps the file when removing it would leave a record invalid" do
      post = create :post
      post.cover.attach(create_blob(filename: "cover.txt"))
      post.update_column(:name, nil)

      delete "/admin/media-library/#{post.cover.blob.id}"

      expect(post.reload.cover).to be_attached
      follow_redirect!
      expect(response.body).to include("This file can't be removed from Post ##{post.to_param}: Name can't be blank")
    end
  end

  describe "attached to" do
    it "links to the record the blob is attached to" do
      post = create :post
      post.cover.attach(create_blob(filename: "cover.txt"))

      get "/admin/media-library/#{post.cover.blob.id}/edit"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("/admin/resources/posts/#{post.to_param}")
    end

    # https://github.com/avo-hq/avo/issues/3802
    it "renders when the attached record no longer exists" do
      post = create :post
      post.cover.attach(create_blob(filename: "orphan.txt"))
      blob = post.cover.blob
      # `delete` skips callbacks, leaving the attachment row pointing at a missing record.
      post.delete

      get "/admin/media-library/#{blob.id}/edit"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Post ##{post.id}")
      expect(response.body).not_to include("/admin/resources/posts/#{post.to_param}")
    end

    # A record can exist yet have no Avo resource. Rich text embeds are the common case:
    # the blob's attachment points at an ActionText::RichText, not at the model with the field.
    it "renders when the attached record has no Avo resource" do
      blob = create_blob(filename: "embed.txt")
      event = create :event, body: %(<action-text-attachment sgid="#{blob.attachable_sgid}"></action-text-attachment>)

      get "/admin/media-library/#{blob.id}/edit"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("ActionText::RichText ##{event.body.id}")
    end

    it "renders and deletes a file whose record's class the app has removed" do
      post = create :post
      post.cover.attach(create_blob(filename: "legacy.txt"))
      blob = post.cover.blob
      post.cover_attachment.update_columns(record_type: "RemovedModel")

      get "/admin/media-library/#{blob.id}/edit"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("RemovedModel ##{post.id}")

      delete "/admin/media-library/#{blob.id}"

      expect(ActiveStorage::Blob.exists?(blob.id)).to be false
    end

    it "warns before deleting that the file goes from the records it is attached to" do
      post = create :post
      post.cover.attach(create_blob(filename: "cover.txt"))

      get "/admin/media-library/#{post.cover.blob.id}/edit"

      confirm = Capybara.string(response.body).find_button("Delete")["data-turbo-confirm"]
      expect(confirm).to eq(%(Are you sure? Deleting this file also removes it from Post "#{post.name}"))
    end
  end

  it "renders the index grid even when a listed blob has a blank filename" do
    broken = create_image_blob
    broken.update_column(:filename, "")

    get "/admin/media-library"

    expect(response).to have_http_status(:ok)
    expect(response.body).to include(ActionView::RecordIdentifier.dom_id(broken))
    expect(response.body).to include("media-library__item-thumbnail-image")
    expect(response.body).to include("/rails/active_storage/representations/redirect/")
    expect(response.body).to include("attachment.jpg")
  end

  # AVO-1416: the attach modal has to be wide enough for the media grid.
  it "renders the attach modal at the wide size" do
    get "/admin/attach-media", headers: {"Turbo-Frame" => Avo::MODAL_FRAME_ID.to_s}

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("modal--width-5xl")
  end

  it "exposes routable blob URLs in attach mode when a listed blob has a blank filename" do
    broken = create_image_blob
    broken.update_column(:filename, "")

    get "/admin/attach-media"

    expect(response).to have_http_status(:ok)
    expect(response.body).to include(ActionView::RecordIdentifier.dom_id(broken))
    expect(response.body).to include('data-media-library-path-param="/rails/active_storage/blobs/redirect/')
    expect(response.body).to include('data-media-library-url-param="http')
    expect(response.body).to include("attachment.jpg")
  end

  # Stands in for an authorization client: an owner-only policy and scope on Post, and Events named "Private" hidden.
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
      create_blob(filename: filename).tap { |blob| post.cover.attach(blob) }
    end

    def embedded_in(event_name, filename)
      create_blob(filename: filename).tap do |blob|
        create :event, name: event_name, body: %(<action-text-attachment sgid="#{blob.attachable_sgid}"></action-text-attachment>)
      end
    end

    def listed_ids = Capybara.string(response.body).all(".grid-card").map { |card| card[:id] }

    def dom_ids(blobs) = blobs.map { |blob| ActionView::RecordIdentifier.dom_id(blob) }

    it "lists unattached files and the files of records inside the user's policy scope, embeds included" do
      listed = [create_blob(filename: "unattached.txt"), attached_to(own_post, "mine.txt"), embedded_in("Public", "embed.txt")]
      # A page of newer files the user can't see, which must not push the others off the first page.
      their_post.attachments.attach(Array.new(24) { create_blob(filename: "theirs.txt") })
      embedded_in("Private", "private-embed.txt")
      # No policy speaks for a file whose record is gone, or whose model's name is now a module.
      attached_to(create(:post, user: admin_user), "gone.txt").attachments.sole.record.delete
      attached_to(own_post, "module.txt").attachments.sole.update_columns(record_type: "Kernel")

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
          Sibling.create!(name: name).photo.attach(blob)
        end
      end

      get "/admin/media-library"

      expect(listed_ids).to eq(dom_ids([shown]))

      get "/admin/media-library/#{shown.id}/edit"

      expect(response).to have_http_status(:ok)
      expect_refused { get "/admin/media-library/#{hidden.id}/edit" }
    end

    it "refuses to open a file when no record it is attached to lets the user see it" do
      blob = attached_to(their_post, "theirs.txt")

      expect_refused { get "/admin/media-library/#{blob.id}/edit" }
      login_as admin_user
      expect_refused { get "/admin/media-library/#{blob.id}/rows", as: :turbo_stream }
    end

    it "opens a file one of its records lets the user see, and names only that record" do
      blob = attached_to(own_post, "both.txt")
      their_post.cover.attach(blob)

      get "/admin/media-library/#{blob.id}/edit"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("/admin/resources/posts/#{own_post.to_param}")
      expect(response.body).not_to include("Theirs")
      expect(response.body).not_to include("/admin/resources/posts/#{their_post.to_param}")
      expect(Capybara.string(response.body).find_button("Delete")["data-turbo-confirm"])
        .to eq(%(Are you sure? Deleting this file also removes it from Post "Mine" and a record you can't open))
    end

    it "refuses to rename a file that a record the user can't see also holds" do
      blob = attached_to(own_post, "original.txt")
      their_post.cover.attach(blob)

      patch "/admin/media-library/#{blob.id}", params: {blob: {filename: "renamed.txt"}}

      expect(blob.reload.filename.to_s).to eq("original.txt")
    end

    context "when a record refuses the download of its file" do
      # An embed has no download rule, so refusing one for it changes nothing.
      let(:refused) { [:download_cover, :download_embeds] }

      it "neither lists nor opens the file, and still lists an embed" do
        blob = attached_to(own_post, "mine.txt")
        embed = embedded_in("Public", "embed.txt")

        get "/admin/media-library"

        expect(listed_ids).to eq(dom_ids([embed]))
        expect_refused { get "/admin/media-library/#{blob.id}/edit" }
      end
    end

    context "when a record refuses update" do
      let(:refused) { [:update] }

      it "refuses to rename a file attached to it" do
        blob = attached_to(own_post, "original.txt")

        patch "/admin/media-library/#{blob.id}", params: {blob: {filename: "renamed.txt"}}

        expect(response).to redirect_to("/admin/media-library/#{blob.id}/edit")
        expect(flash[:error]).to eq("You aren't allowed to change a file attached to a record you can't edit.")
        expect(blob.reload.filename.to_s).to eq("original.txt")
      end

      it "keeps a file embedded in its rich text" do
        blob = embedded_in("Public", "embed.txt")

        delete "/admin/media-library/#{blob.id}"

        expect(response).to redirect_to("/admin/media-library/#{blob.id}/edit")
        expect(ActiveStorage::Blob.exists?(blob.id)).to be true
      end
    end

    it "keeps a file that is also attached to something no policy speaks for" do
      blob = attached_to(own_post, "cover.txt")
      gone = create :post, user: admin_user
      gone.cover.attach(blob)
      gone.delete

      delete "/admin/media-library/#{blob.id}"

      expect(response).to redirect_to("/admin/media-library/#{blob.id}/edit")
      expect(own_post.reload.cover).to be_attached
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
      blob = create_blob

      with_visible(-> { false }) do
        expect_refused { get "/admin/media-library/#{blob.id}" }
      end
    end

    it "refuses to open the edit page when the library is not visible to the user" do
      blob = create_blob(filename: "secret.txt")

      with_visible(-> { false }) do
        expect_refused { get "/admin/media-library/#{blob.id}/edit" }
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

        get "/admin/media-library/#{blob.id}/edit"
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
