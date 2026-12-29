require "rails_helper"

RSpec.describe "KeyValueFields", type: :system do
  describe "labels" do
    let!(:project) { create :project, meta: {foo: "bar"} }
    let(:label) { %(The "key" <img src="x" onerror="alert(1)">) }

    it "shows a label that holds quotes and markup as text" do
      allow_any_instance_of(Avo::Fields::KeyValueField).to receive(:options).and_wrap_original do |options|
        options.call.merge(key_label: label, delete_text: label, reorder_text: label)
      end

      visit "/admin/resources/projects/#{project.id}/edit"
      wait_for_loaded

      meta_element = find_field_element("meta")

      expect(meta_element.find(".key-value-input-key")[:placeholder]).to eq label
      # Tippy moves the title into has-data-tippy once it picks the button up.
      delete_button = meta_element.find('[data-button="delete-row"]')
      expect(delete_button[:title].presence || delete_button["has-data-tippy"]).to eq label
      expect(meta_element).not_to have_css "img"
    end
  end

  describe "without value" do
    let!(:project) { create :project, meta: "" }

    context "show" do
      it "displays the projects empty meta (dash)" do
        visit "/admin/resources/projects/#{project.id}"

        expect(find_field_value_element("meta")).to have_text empty_dash
      end
    end

    context "edit" do
      it "has the projects meta label, table header, add button" do
        visit "/admin/resources/projects/#{project.id}/edit"
        wait_for_loaded

        meta_element = find_field_element("meta")

        expect(meta_element).to have_text "META"

        expect(meta_element).to have_text "META KEY"
        expect(meta_element).to have_text "META VALUE"
        expect(meta_element).to have_css ".key-value"
        expect(meta_element).to have_css ".key-value__table"
        expect(meta_element).to have_css ".key-value__header"
        expect(meta_element).to have_selector '[data-button="add-row"]'
      end

      it "does not save a value for the disabled value input" do
        visit "/admin/resources/projects/#{project.id}/edit"
        wait_for_loaded

        meta_element = find_field_element("meta")

        expect(meta_element).not_to have_selector 'input[placeholder="Meta key"]'
        expect(meta_element).not_to have_selector 'input[placeholder="Meta value"]'
        expect(meta_element).not_to have_selector '[data-button="delete-row"]'

        find('[data-button="add-row"]').click

        expect(meta_element).to have_selector 'input[placeholder="Meta key"]'
        expect(meta_element).to have_selector 'input[placeholder="Meta value"]'
        expect(meta_element).to have_selector '[data-button="delete-row"]'

        find('input[placeholder="Meta key"]').set("Test Key")
        # The value input is disabled, so write the value straight into the JSON the form submits
        json_input = meta_element.find('[data-key-value-target="input"]', visible: false)
        page.execute_script("arguments[0].value = arguments[1]", json_input, {"Test Key" => "Test Value"}.to_json)

        save

        expect(current_path).to eql "/admin/resources/projects/#{project.id}"

        expect(meta_element).to have_selector 'input[placeholder="Meta key"][disabled="disabled"]'
        expect(meta_element).to have_selector 'input[placeholder="Meta value"][disabled="disabled"]'

        keys = page.all('input[placeholder="Meta key"][disabled="disabled"]')
        values = page.all('input[placeholder="Meta value"][disabled="disabled"]')

        expect(keys[0].value).to eq "Test Key"
        expect(values[0].value).to eq ""
      end

      it "focuses the new row's key input after adding a row" do
        visit "/admin/resources/projects/#{project.id}/edit"
        wait_for_loaded

        find('[data-button="add-row"]').click

        expect(find_field_element("meta")).to have_selector 'input[placeholder="Meta key"]'

        focused_placeholder = page.evaluate_script("document.activeElement && document.activeElement.getAttribute('placeholder')")
        expect(focused_placeholder).to eq "Meta key"
      end

      it "adds a row to meta table and no input values" do
        visit "/admin/resources/projects/#{project.id}/edit"
        wait_for_loaded

        meta_element = find_field_element("meta")

        expect(meta_element).not_to have_selector 'input[placeholder="Meta key"]'
        expect(meta_element).not_to have_selector 'input[placeholder="Meta value"]'
        expect(meta_element).not_to have_selector '[data-button="delete-row"]'

        find("[data-button='add-row']").click

        expect(meta_element).to have_selector 'input[placeholder="Meta key"]'
        expect(meta_element).to have_selector 'input[placeholder="Meta value"]'
        expect(meta_element).to have_selector '[data-button="delete-row"]'

        save

        expect(current_path).to eql "/admin/resources/projects/#{project.id}"

        expect(meta_element).not_to have_selector 'input[placeholder="Meta key"][disabled="disabled"]'
        expect(meta_element).not_to have_selector 'input[placeholder="Meta value"][disabled="disabled"]'
      end
    end
  end

  describe "with a value that looks like markup" do
    let!(:project) { create :project, meta: {"width < 10" => "1 < 2 & 3", "img" => "<img src=x onerror=alert(1)>"} }

    before do
      Avo::Resources::Project.with_temporary_items do
        field :name
        field :meta, as: :key_value
      end
    end

    after { Avo::Resources::Project.restore_items_from_backup }

    it "shows it as text and saves it unchanged" do
      visit "/admin/resources/projects/#{project.id}/edit"
      wait_for_loaded

      meta_element = find_field_element("meta")
      expect(meta_element.all(".key-value-input-key").map(&:value)).to contain_exactly("width < 10", "img")
      expect(meta_element.all(".key-value-input-value").map(&:value)).to contain_exactly("1 < 2 & 3", "<img src=x onerror=alert(1)>")
      expect(meta_element).not_to have_css "img"

      meta_element.all(".key-value-input-value").find { |input| input.value == "1 < 2 & 3" }.fill_in with: "1 < 2 & 4"
      save

      expect(page).to have_current_path("/admin/resources/projects/#{project.id}")
      expect(project.reload.meta).to eq("width < 10" => "1 < 2 & 4", "img" => "<img src=x onerror=alert(1)>")
    end
  end

  describe "with value" do
    let!(:meta_data) { {foo: "bar", hey: "hi"} }
    let!(:project) { create :project, meta: meta_data }

    context "show" do
      it "displays the projects meta" do
        visit "/admin/resources/projects/#{project.id}"
        wait_for_loaded

        meta_element = find_field_element("meta")

        expect(meta_element).to have_selector 'input[placeholder="Meta key"][disabled="disabled"]'
        expect(meta_element).to have_selector 'input[placeholder="Meta value"][disabled="disabled"]'

        keys = page.all('input[placeholder="Meta key"][disabled="disabled"]')
        values = page.all('input[placeholder="Meta value"][disabled="disabled"]')

        expect(keys[0].value).to eq "foo"
        expect(values[0].value).to eq "bar"

        expect(keys[1].value).to eq "hey"
        expect(values[1].value).to eq "hi"
      end
    end

    context "edit" do
      let!(:project) { create :project, meta: meta_data }

      it "has the projects meta label, table header, table rows (2), buttons" do
        visit "/admin/resources/projects/#{project.id}/edit"
        wait_for_loaded

        meta_element = find_field_element("meta")

        expect(meta_element).to have_text "META"

        expect(meta_element).to have_text "META KEY"
        expect(meta_element).to have_text "META VALUE"
        expect(meta_element).to have_css ".key-value"
        expect(meta_element).to have_css ".key-value__table"
        expect(meta_element).to have_css ".key-value__header"

        expect(meta_element).to have_selector '[data-button="add-row"]'
        expect(meta_element).to have_selector '[data-button="delete-row"]'

        keys = page.all('input[placeholder="Meta key"]')
        values = page.all('input[placeholder="Meta value"]')

        expect(keys[0].value).to eq "foo"
        expect(values[0].value).to eq "bar"

        expect(keys[1].value).to eq "hey"
        expect(values[1].value).to eq "hi"
      end

      it "deletes first row" do
        visit "/admin/resources/projects/#{project.id}/edit"
        wait_for_loaded

        delete_buttons = page.all('[data-button="delete-row"]')
        delete_buttons[0].click

        save

        expect(current_path).to eql "/admin/resources/projects/#{project.id}"

        keys = page.all('input[placeholder="Meta key"][disabled="disabled"]')
        values = page.all('input[placeholder="Meta value"][disabled="disabled"]')

        expect(keys[0].value).to eq "hey"
        expect(values[0].value).to eq "hi"

        expect(keys[1]).not_to be_present
        expect(values[1]).not_to be_present
      end

      it "deletes second row" do
        visit "/admin/resources/projects/#{project.id}/edit"
        wait_for_loaded

        meta_element = find_field_element("meta")

        expect(meta_element).to have_selector('[data-button="delete-row"]', count: 2)

        # Delete the first row
        all('[data-button="delete-row"]')[1].click

        # check how many delete buttons are present
        expect(meta_element).to have_selector('[data-button="delete-row"]', count: 1)

        # Check the values to be the ones on the first row
        expect(page.first('input[placeholder="Meta key"]').value).to eq "foo"
        expect(page.first('input[placeholder="Meta value"]').value).to eq "bar"

        # Delete the second row
        first('[data-button="delete-row"]').click
        expect(meta_element).not_to have_selector('[data-button="delete-row"]')

        save

        expect(current_path).to eql "/admin/resources/projects/#{project.id}"

        expect(find_field_value_element("meta")).to have_text empty_dash
      end

      it "checks for plus and delete tooltips on hover" do
        visit "/admin/resources/projects/#{project.id}/edit"
        wait_for_loaded

        add_button = page.find('[data-button="add-row"]')
        expect(page).not_to have_text "New item"
        add_button.hover
        expect(page).to have_text "New item"

        delete_buttons = page.all('[data-button="delete-row"]')
        expect(page).not_to have_text "Remove item"
        delete_buttons[0].hover
        expect(page).to have_text "Remove item"
      end

      it "adds a row to meta table only with key" do
        visit "/admin/resources/projects/#{project.id}/edit"
        wait_for_loaded

        meta_element = find_field_element("meta")

        find("[data-button='add-row']").click

        expect(meta_element).to have_selector 'input[placeholder="Meta key"]'
        expect(meta_element).to have_selector 'input[placeholder="Meta value"]'

        keys = page.all('input[placeholder="Meta key"]')
        page.all('input[placeholder="Meta value"]')

        keys[2].set("Test Key")

        save

        expect(current_path).to eql "/admin/resources/projects/#{project.id}"

        keys = page.all('input[placeholder="Meta key"][disabled="disabled"]')
        values = page.all('input[placeholder="Meta value"][disabled="disabled"]')

        expect(keys[2].value).to eq "Test Key"
        expect(values[2].value).to eq ""
      end
    end
  end

  describe "with null values" do
    let!(:meta_data) { {"foo" => nil, nil => "bar"} }
    let!(:project) { create :project, meta: meta_data }

    context "show" do
      it "does not show null keys or values" do
        visit "/admin/resources/projects/#{project.id}"
        wait_for_loaded

        keys = page.all('input[placeholder="Meta key"][disabled="disabled"]')
        values = page.all('input[placeholder="Meta value"][disabled="disabled"]')

        expect(keys[0].value).to eq "foo"
        expect(values[0].value).to eq ""

        expect(keys[1].value).to eq ""
        expect(values[1].value).to eq "bar"
      end
    end

    context "edit" do
      let!(:project) { create :project, meta: meta_data }

      it "has the projects meta label, table header, table rows (2), buttons" do
        visit "/admin/resources/projects/#{project.id}/edit"
        wait_for_loaded

        meta_element = find_field_element("meta")

        expect(meta_element).to have_text "META"

        keys = page.all('input[placeholder="Meta key"]')
        values = page.all('input[placeholder="Meta value"]')

        expect(keys[0].value).to eq "foo"
        expect(values[0].value).to eq ""

        expect(keys[1].value).to eq ""
        expect(values[1].value).to eq "bar"
      end
    end
  end

  describe "with double quotes in keys and values" do
    let!(:meta_data) { {'key with "quotes"' => 'value with "quotes"', "normal" => "plain"} }
    let!(:project) { create :project, meta: meta_data }

    context "show" do
      it "displays the full untruncated keys and values" do
        visit "/admin/resources/projects/#{project.id}"
        wait_for_loaded

        keys = page.all('input[placeholder="Meta key"][disabled="disabled"]')
        values = page.all('input[placeholder="Meta value"][disabled="disabled"]')

        expect(keys[0].value).to eq 'key with "quotes"'
        expect(values[0].value).to eq 'value with "quotes"'

        expect(keys[1].value).to eq "normal"
        expect(values[1].value).to eq "plain"
      end
    end

    context "edit" do
      it "displays and round-trips keys and values with double quotes" do
        visit "/admin/resources/projects/#{project.id}/edit"
        wait_for_loaded

        keys = page.all('input[placeholder="Meta key"]')
        values = page.all('input[placeholder="Meta value"]')

        expect(keys[0].value).to eq 'key with "quotes"'
        expect(values[0].value).to eq 'value with "quotes"'

        expect(keys[1].value).to eq "normal"
        expect(values[1].value).to eq "plain"

        save

        expect(current_path).to eql "/admin/resources/projects/#{project.id}"

        keys = page.all('input[placeholder="Meta key"][disabled="disabled"]')
        values = page.all('input[placeholder="Meta value"][disabled="disabled"]')

        expect(keys[0].value).to eq 'key with "quotes"'
        expect(values[0].value).to eq 'value with "quotes"'

        expect(keys[1].value).to eq "normal"
        expect(values[1].value).to eq "plain"
      end
    end
  end

  describe "with 0 and false" do
    let!(:comment) { create :comment }

    context "show" do
      it "displays the comment key_value field with correct values" do
        visit "/admin/resources/comments/#{comment.id}"
        wait_for_loaded

        key_value_element = find_field_element("key_value")

        # Find all key and value inputs using class selectors
        keys = key_value_element.all('input.key-value-input-key[disabled="disabled"]')
        values = key_value_element.all('input.key-value-input-value[disabled="disabled"]')

        expect(keys.length).to eq 2
        expect(values.length).to eq 2

        expect(keys[0].value).to eq "key_value_1"
        expect(values[0].value).to eq "0"

        expect(keys[1].value).to eq "key_value_3"
        expect(values[1].value).to eq "false"
      end
    end

    context "edit" do
      it "preserves types when changing 0 to 1 (Integer) and false to true (Boolean)" do
        expect(TestBuddy).to receive(:hi).with("[Integer, TrueClass]").at_least(:once)

        visit "/admin/resources/comments/#{comment.id}/edit"
        wait_for_loaded

        key_value_element = find_field_element("key_value")

        # Find all key and value inputs using class selectors
        keys = key_value_element.all("input.key-value-input-key")
        values = key_value_element.all("input.key-value-input-value")

        # Verify initial values
        expect(keys[0].value).to eq "key_value_1"
        expect(values[0].value).to eq "0"
        expect(keys[1].value).to eq "key_value_3"
        expect(values[1].value).to eq "false"
        # Change 0 to 1
        values[0].set("1")
        # Change false to true
        values[1].set("true")

        save
      end
    end
  end

  describe "with suggestions" do
    let!(:playground) { Playground.create!(name: "Headers", key_value_data: {"X-Request-Id" => "abc"}) }

    def suggestions_shown
      find(".key-value__suggestions", visible: true).all("[role='option']").map(&:text)
    end

    it "suggests keys, then the values for the chosen key" do
      visit "/admin/resources/playgrounds/#{playground.id}/edit"
      wait_for_loaded

      key_value_element = find_field_element("key_value_data")
      key_value_element.find("[data-button='add-row']").click

      # The new row's key input is focused, so the unused suggested keys open right away
      expect(suggestions_shown).to eq ["Content-Type", "Accept", "Authorization"]

      key_input = key_value_element.all(".key-value-input-key").last
      key_input.send_keys("acc")
      expect(suggestions_shown).to eq ["Accept"]

      key_input.send_keys(:backspace, :backspace, :backspace, "cont")
      find(".key-value__suggestions [role='option']", text: "Content-Type").click

      expect(key_input.value).to eq "Content-Type"
      value_input = key_value_element.all(".key-value-input-value").last
      expect(page.evaluate_script("document.activeElement.classList.contains('key-value-input-value')")).to be true
      expect(suggestions_shown).to eq ["application/json", "text/html"]

      value_input.send_keys(:down, :down, :enter)
      expect(value_input.value).to eq "text/html"
      expect(page).to have_no_css(".key-value__suggestions", visible: true)

      save

      expect(playground.reload.key_value_data).to eq({"X-Request-Id" => "abc", "Content-Type" => "text/html"})
    end

    it "closes with escape and does not suggest a key another row already uses" do
      playground.update!(key_value_data: {"Accept" => "*/*"})
      visit "/admin/resources/playgrounds/#{playground.id}/edit"
      wait_for_loaded

      find_field_element("key_value_data").find("[data-button='add-row']").click
      expect(suggestions_shown).to eq ["Content-Type", "Authorization"]

      find_field_element("key_value_data").all(".key-value-input-key").last.send_keys(:escape)
      expect(page).to have_no_css(".key-value__suggestions", visible: true)
    end

    it "does not save suggestions the user did not fill in" do
      visit "/admin/resources/playgrounds/#{playground.id}/edit"
      wait_for_loaded

      save

      expect(page).to have_current_path("/admin/resources/playgrounds/#{playground.id}")
      expect(playground.reload.key_value_data).to eq({"X-Request-Id" => "abc"})
    end

    it "does not render suggestions on show" do
      visit "/admin/resources/playgrounds/#{playground.id}"

      expect(find_field_element("key_value_data")).not_to have_css(".key-value__suggestions", visible: false)
    end
  end
end
