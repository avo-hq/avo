require "rails_helper"

RSpec.describe "SelectAll", type: :system do
  let!(:per_page) { 2 }
  # Create per_page + 1 Spec Salmons because otherwise with exactly 1 page they're already all selected
  let!(:spec_salmon_number) { per_page + 1 }
  let!(:total_fish) { per_page + spec_salmon_number }
  let!(:info_string) { "records selected on this page from a total of" }
  let!(:random_fishes) { create_list :fish, per_page }
  let!(:salmon) { create_list :fish, spec_salmon_number, name: "Spec Salmon" }
  let!(:url) { "/admin/resources/fish?per_page=#{per_page}" }

  describe "without applied filters" do
    context "select first page" do
      it "releases the fish from the selected page" do
        visit url

        check_select_all

        release_fish

        expect(page).to have_text "#{per_page} fish released with message '' by ."
      end
    end

    context "select all records" do
      it "releases all fishes" do
        visit url

        check_select_all
        expect_all_message

        click_on "Select all matching"
        expect_all_matching_message

        release_fish

        expect(page).to have_text "#{total_fish} fish released with message '' by ."
      end
    end

    context "press undo" do
      it "releases the fish from the selected page" do
        visit url

        check_select_all
        expect_all_message

        click_on "Select all matching"
        expect_all_matching_message

        click_on "Undo"
        expect_all_message

        release_fish

        expect(page).to have_text "#{per_page} fish released with message '' by ."
      end
    end

    context "uncheck one of them" do
      it "releases the fish from the selected page - 1" do
        visit url

        check_select_all
        expect_all_message

        click_on "Select all matching"
        expect_all_matching_message

        uncheck_first_record
        release_fish

        expect(page).to have_text "#{per_page - 1} fish released with message '' by ."
      end
    end
  end

  describe "on the grid view" do
    let!(:url) { "/admin/resources/fish?per_page=#{per_page}&view_type=grid" }

    it "releases the fish from the selected page" do
      visit url

      check_select_all
      expect_all_message

      release_fish

      expect(page).to have_text "#{per_page} fish released with message '' by ."
    end

    it "checks the select all box once every card is checked" do
      visit url

      # A card shows its checkbox only on hover.
      cards = all("[data-component-name='avo/index/grid_item_component']")
      cards.each do |card|
        card.hover
        card.find(:css, record_selector_checkbox_selector).set(true)
      end
      expect(page).to have_checked_field("Select all")

      cards.first.hover
      cards.first.find(:css, record_selector_checkbox_selector).set(false)
      expect(page).to have_unchecked_field("Select all")
      expect(page.evaluate_script("document.querySelector(\"input[name='Select all']\").indeterminate")).to be true
    end

    it "releases all fishes" do
      visit url

      check_select_all
      click_on "Select all matching"
      expect_all_matching_message

      release_fish

      expect(page).to have_text "#{total_fish} fish released with message '' by ."
    end
  end

  describe "with applied filters" do
    context "select all" do
      it "releases all fish from applied filter" do
        visit url

        open_filters_menu
        expect(page).to have_text "Name filter"
        fill_in "avo_filters_name_filter", with: "Spec Salmon"
        click_on "Filter by name"
        wait_for_loaded

        check_select_all
        expect(page).to have_text "#{per_page} records selected on this page from a total of #{spec_salmon_number}"

        click_on "Select all matching"

        expect(page).to have_text "#{spec_salmon_number} records selected from all pages"
        release_fish

        expect(page).to have_text "#{spec_salmon_number} fish released with message '' by ."
      end
    end

    # avo-hq/avo#3711
    context "an action's message reads the index query" do
      around do |example|
        actions = [Avo::Actions::ReleaseFish, Avo::Actions::Sub::DummyAction]
        original_messages = actions.map(&:message)
        actions.each { |action| action.message = -> { "Matching the filters: #{index_query.count}" } }
        example.run
        actions.zip(original_messages).each { |action, message| action.message = message }
      end

      before do
        visit url

        open_filters_menu
        fill_in "avo_filters_name_filter", with: "Spec Salmon"
        click_on "Filter by name"
        wait_for_loaded
      end

      it "counts every filtered record while only one is selected" do
        find(:css, record_selector_checkbox_selector, match: :first).set(true)
        open_panel_action(action_name: "Release fish")

        expect(page).to have_text "Matching the filters: #{spec_salmon_number}"

        run_action
        expect(page).to have_text "1 fish released"
      end

      it "counts every filtered record when a standalone action runs with nothing selected" do
        open_panel_action(action_name: "Dummy action")

        expect(page).to have_text "Matching the filters: #{spec_salmon_number}"
      end

      [[:table, :collection], [:grid, :collection], [:grid, :records]].each do |view_type, region|
        context "with a replaced #{region} on the #{view_type} view" do
          let!(:url) { "/admin/resources/fish?per_page=#{per_page}&view_type=#{view_type}" }

          around do |example|
            replacements = Avo::Resources::Fish.index_slot_replacements
            Avo::Resources::Fish.index_slot(region, replace: true) { tag.p("Custom fish summary") }
            example.run
          ensure
            Avo::Resources::Fish.index_slot_replacements = replacements
          end

          it "keeps the filtered query available to standalone actions" do
            expect(page).to have_text "Custom fish summary"
            open_panel_action(action_name: "Dummy action")

            expect(page).to have_text "Matching the filters: #{spec_salmon_number}"
          end
        end
      end

      context "on the grid view" do
        let!(:url) { "/admin/resources/fish?per_page=#{per_page}&view_type=grid" }

        it "counts every filtered record when a standalone action runs with nothing selected" do
          expect(page).to have_css "[data-component-name='avo/index/grid_item_component']"

          open_panel_action(action_name: "Dummy action")

          expect(page).to have_text "Matching the filters: #{spec_salmon_number}"
        end
      end
    end

    describe "countless resource" do
      context "select all" do
        it "display contless messages" do
          pagination = Avo::Resources::Fish.pagination
          Avo::Resources::Fish.pagination = -> do
            {
              type: :countless
            }
          end

          visit url

          expect(page).not_to have_css(".pagination__info")

          within("nav.pagy.series-nav") do
            expect(page).to have_css("[aria-current='page']", text: "1")
            expect(page).to have_css("a", text: "2")
          end

          check_select_all
          expect(page).to have_text "2 records selected on this page"

          click_on "Select all matching"
          expect(page).to have_text "All records selected from all pages"

          Avo::Resources::Fish.pagination = -> do
            {
              type: :countless,
              slots: 0
            }
          end

          visit url

          within("nav.pagy.series-nav") do
            expect(page).not_to have_css("[aria-current='page']", text: "1")
            expect(page).not_to have_css("a", text: "2")
          end

          check_select_all
          expect(page).to have_text "2 records selected on this page"

          click_on "Select all matching"
          expect(page).to have_text "All records selected from all pages"

          Avo::Resources::Fish.pagination = pagination
        end
      end
    end
  end

  describe "selecting the page from the header checkbox" do
    # More than one page at both sizes, so both runs render the same "select all matching" banner.
    let!(:random_fishes) { create_list :fish, 20 }

    def style_recalculations_for_select_all(rows)
      visit "/admin/resources/fish?per_page=#{rows}&view_type=table"
      expect(page).to have_css("[data-item-select-all-target='itemCheckbox']", count: rows)

      cdp = page.driver.browser.page
      cdp.command("Performance.enable")
      count = -> { cdp.command("Performance.getMetrics")["metrics"].find { _1["name"] == "RecalcStyleCount" }["value"] }
      before = count.call
      page.evaluate_async_script(<<~JS)
        const done = arguments[0]
        document.querySelector("[data-item-select-all-target='checkbox']").click()
        requestAnimationFrame(() => setTimeout(done, 0))
      JS
      expect(page).to have_css("[data-item-select-all-target='itemCheckbox']:checked", count: rows)

      count.call - before
    end

    it "costs the browser no more style work on a longer page" do
      expect(style_recalculations_for_select_all(8)).to be <= style_recalculations_for_select_all(2) + 1
    end

    # Each read of the row checkboxes walks the whole table, so reading them once per row made a click cost rows^2.
    def row_reads_for_select_all(rows)
      visit "/admin/resources/fish?per_page=#{rows}&view_type=table"
      expect(page).to have_css("[data-item-select-all-target='itemCheckbox']", count: rows)

      reads = page.evaluate_async_script(<<~JS)
        const done = arguments[0]
        const element = document.querySelector("[data-controller~='item-select-all']")
        const controller = window.Stimulus.getControllerForElementAndIdentifier(element, "item-select-all")
        let owner = controller
        while (!Object.getOwnPropertyDescriptor(owner, "itemCheckboxTargets")) owner = Object.getPrototypeOf(owner)
        const { get } = Object.getOwnPropertyDescriptor(owner, "itemCheckboxTargets")
        let reads = 0
        Object.defineProperty(controller, "itemCheckboxTargets", { get() { reads += 1; return get.call(this) } })
        document.querySelector("[data-item-select-all-target='checkbox']").click()
        requestAnimationFrame(() => setTimeout(() => done(reads), 0))
      JS
      expect(page).to have_css("[data-item-select-all-target='itemCheckbox']:checked", count: rows)
      expect(page).to have_css("tr.selected-row", count: rows)
      # Zero would mean the counter missed the getter, and 0 == 0 would pass.
      expect(reads).to be_positive

      reads
    end

    it "reads the rows as often on a longer page" do
      expect(row_reads_for_select_all(8)).to eq row_reads_for_select_all(2)
    end

    it "leaves a disabled row checkbox unselected" do
      visit "/admin/resources/fish?per_page=8&view_type=table"
      checkboxes = all("[data-item-select-all-target='itemCheckbox']", count: 8)
      page.execute_script("arguments[0].disabled = true", checkboxes.first)

      check_select_all

      expect(page).to have_css("[data-item-select-all-target='itemCheckbox']:checked", count: 7)
      expect(checkboxes.first).not_to be_checked
      expect(page).to have_css("tr.selected-row", count: 7)
    end
  end
end

def uncheck_first_record
  find(:css, record_selector_checkbox_selector, match: :first).set(false)
  expect(page).not_to have_text info_string
end

def press_button_and_expect(button:, selected:, total:, string:)
  find("span", text: button).click
  # expect(page).to have_text selected_info_string(selected, total)
end

def release_fish
  open_panel_action(action_name: "Release fish")
  run_action
end

def expect_all_message
  expect(page).to have_text "#{per_page} records selected on this page from a total of #{total_fish}"
end

def expect_all_matching_message
  expect(page).to have_text "#{total_fish} records selected from all pages"
end

def selected_info_string(selected, number_of_fish)
  "#{selected} #{info_string} #{number_of_fish}"
end
