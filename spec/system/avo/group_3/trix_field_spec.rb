require "rails_helper"

RSpec.describe "TrixField", type: :system do
  describe "without value" do
    let!(:post) { create :post, body: "" }

    context "show" do
      it "displays the posts empty body (dash)" do
        visit "/admin/resources/posts/#{post.to_param}"

        expect(find_field_element("body")).to have_text empty_dash
      end
    end

    context "edit" do
      it "has the posts body label and empty trix editor and placeholder" do
        visit "/admin/resources/posts/#{post.to_param}/edit"

        body_element = find_field_element("body")

        expect(body_element).to have_text "Body"

        expect(find("#trix_post_body", visible: false)[:placeholder]).to have_text("Enter text")
        expect(find("#trix_post_body", visible: false)).to have_text("")
      end

      it "change the posts body text" do
        visit "/admin/resources/posts/#{post.to_param}/edit"

        fill_in_trix_editor "trix_post_body", with: "Works for us!!!"

        save

        expect(find_field_value_element("body")).to have_text "Works for us!!!"
      end

      it "contains js alert messages translated" do
        visit "/admin/resources/posts/#{post.to_param}/edit"

        upload_warning_message = find("[data-trix-field-upload-warning-value]")[:"data-trix-field-upload-warning-value"]
        expect(upload_warning_message).to eq I18n.t("avo.you_cant_upload_new_resource")

        attachment_disable_message = find("[data-trix-field-attachment-disable-warning-value]")[:"data-trix-field-attachment-disable-warning-value"]
        expect(attachment_disable_message).to eq I18n.t("avo.this_field_has_attachments_disabled")
      end
    end
  end

  describe "with regular value" do
    let!(:body) { "<div>Example trix text.</div>" }
    let!(:post) { create :post, body: body }

    context "show" do
      it "displays the posts body" do
        visit "/admin/resources/posts/#{post.to_param}"

        expect(page).not_to have_link("More content", href: "javascript:void(0);")
        expect(find_field_value_element("body")).to have_text ActionView::Base.full_sanitizer.sanitize(body)
      end

      context "when body has more then 1 line" do
        let!(:body) do
          <<~HTML
            <div>test1</div>
            <div>test2</div>
            <div>test3</div>
            <div>test4</div>
            <div>test5</div>
          HTML
        end

        it "displays correct button" do
          visit "/admin/resources/posts/#{post.to_param}"

          expect(page).to have_link("More content", href: "javascript:void(0);")

          click_on "More content"

          expect(page).to have_link("Less content", href: "javascript:void(0);")

          click_on "Less content"
        end

        it "always_show" do
          Avo::Resources::Post.with_temporary_items do
            field :body, as: :trix, always_show: true
          end

          visit "/admin/resources/posts/#{post.to_param}"

          expect(page).not_to have_link("More content", href: "javascript:void(0);")
          expect(page).not_to have_link("Less content", href: "javascript:void(0);")
        ensure
          Avo::Resources::Post.restore_items_from_backup
        end
      end
    end

    context "edit" do
      it "has the posts body label" do
        visit "/admin/resources/posts/#{post.to_param}/edit"

        body_element = find_field_element("body")

        expect(body_element).to have_text "Body"
      end

      it "has filled simple text in trix editor" do
        visit "/admin/resources/posts/#{post.to_param}/edit"

        expect(find("#trix_post_body", visible: false).value).to eq(body)
      end

      it "change the posts body trix to another simple text value" do
        visit "/admin/resources/posts/#{post.to_param}/edit"

        fill_in_trix_editor "trix_post_body", with: "New example!"

        save

        expect(find_field_value_element("body")).to have_text "New example!"
      end
    end
  end

  describe "Action Text attachments" do
    it "uploads a file on the New form and keeps it attached to the saved record" do
      visit "/admin/resources/playgrounds/new"

      page.execute_script(<<~JS)
        document.querySelector("trix-editor").editor.insertFile(new File(["%PDF-1.4"], "report.pdf", {type: "application/pdf"}))
      JS
      expect(page).to have_css("trix-editor figure[data-trix-attachment*='sgid']")

      save

      expect(Playground.last.trix_content.embeds.map { |embed| embed.filename.to_s }).to eq ["report.pdf"]
      expect(find_field_value_element("trix_content")).to have_text "report.pdf"
    end

    it "uploads a file once after the field was detached and attached again" do
      visit "/admin/resources/playgrounds/new"
      expect(page).to have_css("trix-editor")

      page.execute_script(<<~JS)
        window.trixUploads = 0
        const open = XMLHttpRequest.prototype.open
        XMLHttpRequest.prototype.open = function (method, url, ...rest) {
          if (String(url).includes("/attachments")) window.trixUploads += 1
          return open.call(this, method, url, ...rest)
        }
        const field = document.querySelector("trix-editor").closest("[data-controller~='trix-field']")
        const parent = field.parentNode
        const next = field.nextSibling
        field.remove()
        setTimeout(() => parent.insertBefore(field, next), 100)
      JS
      sleep 0.5

      page.execute_script(<<~JS)
        document.querySelector("trix-editor").editor.insertFile(new File(["%PDF-1.4"], "report.pdf", {type: "application/pdf"}))
      JS
      expect(page).to have_css("trix-editor figure[data-trix-attachment*='sgid']")

      expect(page.evaluate_script("window.trixUploads")).to eq 1
    end

    it "keeps a file inserted from the media library attached to the saved record" do
      blob = ActiveStorage::Blob.create_and_upload!(io: StringIO.new("%PDF-1.4"), filename: "library.pdf", content_type: "application/pdf")
      playground = Playground.create!

      visit "/admin/resources/playgrounds/#{playground.id}/edit"
      find("[data-trix-field-target='controller'] a[href*='attach-media']").click
      find("[data-blob-id='#{blob.id}']").click
      expect(page).to have_css("trix-editor figure[data-trix-attachment*='sgid']")

      save

      expect(playground.reload.trix_content.embeds.map { |embed| embed.filename.to_s }).to eq ["library.pdf"]
      expect(find_field_value_element("trix_content")).to have_text "library.pdf"
    end

    it "attaches a file dropped into the editor a resource tool draws for a field the form hides" do
      Avo::Resources::City.with_temporary_items do
        field :description, as: :trix, attachment_key: :description_file, hide_on: :forms
        tool Avo::ResourceTools::CityEditor, only_on: :forms
      end
      city = create :city

      visit "/admin/resources/cities/#{city.to_param}/edit?show_native_fields=1"
      page.execute_script(<<~JS)
        document.querySelector("trix-editor").editor.insertFile(new File(["png"], "photo.png", {type: "image/png"}))
      JS
      expect(page).to have_css("trix-editor figure[data-trix-attachment*='sgid']")

      expect(city.reload.description_file).to be_attached
    ensure
      Avo::Resources::City.restore_items_from_backup
    end
  end

  describe "trix field with disabled/readonly set to true" do
    let!(:body) { "This is test content for disabled state" }
    let!(:post) { create :post, body: body }

    context "when disabled is set to true" do
      it "displays show page content when disabled is set to true for a trix field" do
        Avo::Resources::Post.with_temporary_items do
          field :body, as: :trix, disabled: true
        end

        visit "/admin/resources/posts/#{post.to_param}/edit"

        expect(page).not_to have_selector("trix-editor")

        expect(page).to have_selector(".trix-content")
        expect(page).to have_text(body)
      ensure
        Avo::Resources::Post.restore_items_from_backup
      end
    end
    context "when readonly is set to true" do
      it "displays show page content when readonly is set to true for a trix field" do
        Avo::Resources::Post.with_temporary_items do
          field :body, as: :trix, readonly: true
        end

        visit "/admin/resources/posts/#{post.to_param}/edit"

        expect(page).not_to have_selector("trix-editor")

        expect(page).to have_selector(".trix-content")
        expect(page).to have_text(body)
      ensure
        Avo::Resources::Post.restore_items_from_backup
      end
    end
  end
end

def fill_in_trix_editor(id, with:)
  find("trix-editor[input='#{id}']").click.set(with)
end
