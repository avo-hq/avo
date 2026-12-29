require "rails_helper"

RSpec.describe "TiptapField", type: :system do
  describe "without value" do
    let!(:product) { create :product, description: "" }

    context "show" do
      it "displays the products empty description (dash)" do
        visit "/admin/resources/products/#{product.id}"

        expect(find_field_element("description")).to have_text empty_dash
      end
    end

    context "edit" do
      it "has the products description label and empty tiptap editor and placeholder" do
        visit "/admin/resources/products/#{product.id}/edit"

        description_element = find_field_element("description")

        expect(description_element).to have_text "Description"

        expect(find("#tiptap_product_description_editor", visible: false)[:placeholder]).to have_text("Enter text")
        expect(find("#tiptap_product_description_editor", visible: false)).to have_text("")
      end

      it "change the products description text" do
        visit "/admin/resources/products/#{product.id}/edit"

        fill_in_tiptap_editor "tiptap_product_description", with: "Works for us!!!"

        save

        expect(find_field_value_element("description")).to have_text "Works for us!!!"
      end
    end
  end

  describe "with regular value" do
    let!(:description) { "<div>Example tiptap text.</div>" }
    let!(:product) { create :product, description: }

    context "show" do
      it "displays the products description" do
        visit "/admin/resources/products/#{product.id}"

        expect(find_field_value_element("description")).to have_text ActionView::Base.full_sanitizer.sanitize(description)
      end
    end

    context "edit" do
      it "undoes and redoes formatting in the submitted description" do
        visit "/admin/resources/products/#{product.id}/edit"

        editor = find("#tiptap_product_description_editor .ProseMirror")
        modifier = (Gem::Platform.local.os == "darwin") ? :meta : :control
        editor.click.send_keys([modifier, "a"])
        bold = find("#tiptap_product_description_editor .tiptap__button--bold")
        bold.click
        expect(editor).to have_css("strong", text: "Example tiptap text.")
        expect(bold).to match_css(".tiptap__button--selected")

        editor.send_keys([modifier, "z"])
        expect(editor).to have_no_css("strong")
        expect(bold).not_to match_css(".tiptap__button--selected")
        editor.send_keys([modifier, :shift, "z"])
        expect(editor).to have_css("strong", text: "Example tiptap text.")
        expect(bold).to match_css(".tiptap__button--selected")

        save
        expect(find_field_value_element("description")).to have_css("strong", text: "Example tiptap text.")
      end

      it "has the products description label" do
        visit "/admin/resources/products/#{product.id}/edit"

        description_element = find_field_element("description")

        expect(description_element).to have_text "Description"
      end

      it "has filled simple text in tiptap editor" do
        visit "/admin/resources/products/#{product.id}/edit"

        expect(find("#tiptap_product_description", visible: false).value).to eq(description)
      end

      it "change the products description tiptap to another simple text value" do
        visit "/admin/resources/products/#{product.id}/edit"

        fill_in_tiptap_editor "tiptap_product_description", with: "New example!"

        save

        expect(find_field_value_element("description")).to have_text "New example!"
      end
    end
  end
end

def fill_in_tiptap_editor(id, with:)
  find("##{id}_editor").find(".ProseMirror").click.set(with)
end
