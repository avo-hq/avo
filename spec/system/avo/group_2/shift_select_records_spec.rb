require "rails_helper"

RSpec.describe "ShiftSelectRecords", type: :system do
  describe "on an index table" do
    let!(:fishes) { create_list :fish, 5 }

    before do
      visit "/admin/resources/fish"

      expect(page).to have_selector record_selector_checkbox_selector, count: fishes.size
    end

    it "selects every row between the two clicks when shift is held" do
      row_checkbox(1).click
      row_checkbox(4).click(:shift)

      expect(checked_row_indexes).to eq [1, 2, 3, 4]
    end

    it "selects the range when shift-clicking upwards" do
      row_checkbox(4).click
      row_checkbox(1).click(:shift)

      expect(checked_row_indexes).to eq [1, 2, 3, 4]
    end

    it "selects the range when it starts on the first row" do
      row_checkbox(0).click
      row_checkbox(2).click(:shift)

      expect(checked_row_indexes).to eq [0, 1, 2]
    end

    it "previews the range on hover when it starts on the first row" do
      row_checkbox(0).click
      find("#{row_selector(3)} .item-selector-cell").hover

      expect(page).to have_css "#{row_selector(1)}.highlighted-row"
      expect(page).to have_css "#{row_selector(2)}.highlighted-row"
    end

    it "checks only the clicked row when shift is not held" do
      row_checkbox(1).click
      row_checkbox(4).click

      expect(checked_row_indexes).to eq [1, 4]
    end
  end

  describe "on a long page" do
    let!(:fishes) { create_list :fish, 72 }

    def style_recalcs
      cdp = page.driver.browser.page
      cdp.command("Performance.enable")
      cdp.command("Performance.getMetrics")["metrics"].find { |metric| metric["name"] == "RecalcStyleCount" }["value"]
    end

    def style_recalcs_for_range(from, to)
      row_checkbox(from).click
      before = style_recalcs
      row_checkbox(to).click(:shift)
      expect(checked_row_indexes).to include(*(from..to))

      style_recalcs - before
    end

    # Clicking each row in the range made the browser recompute styles once per row.
    it "selects a wide range without recomputing styles for every row in it" do
      visit "/admin/resources/fish?per_page=72"
      expect(page).to have_selector record_selector_checkbox_selector, count: 72

      short_range = style_recalcs_for_range(0, 10)
      long_range = style_recalcs_for_range(11, 71)

      expect(checked_row_indexes).to eq (0..71).to_a
      expect(long_range - short_range).to be < 25

      # Checking a box without its events would leave the rows and the actions unaware of the selection.
      expect(page).to have_css "tr.selected-row", count: 72
      action = find("a[data-actions-picker-target='resourceAction']", match: :first, visible: false)
      action_ids = URI.decode_www_form(URI(action[:href]).query).to_h["fields[avo_resource_ids]"].split(",")
      expect(action_ids).to match_array fishes.map { |fish| fish.id.to_s }
    end
  end

  # A show page renders one table per has_many association, and every table numbers its rows from
  # zero, so an index only identifies a row within its own table.
  describe "with more than one table on the page" do
    let!(:person) { create :person }
    let!(:spouses) { create_list :spouse, 4, person: person }

    before do
      visit "/admin/resources/people/#{person.id}"

      expect(page).to have_selector shift_selectable_checkbox_selector, minimum: spouses.size * 2
    end

    it "selects the range inside the table that was clicked" do
      in_table(1) do
        row_checkbox(0).click
        row_checkbox(2).click(:shift)

        expect(checked_row_indexes).to eq [0, 1, 2]
      end

      in_table(0) do
        expect(checked_row_indexes).to be_empty
      end
    end

    it "previews the range inside the table that is hovered" do
      in_table(1) do
        row_checkbox(0).click
        find("#{row_selector(2)} .item-selector-cell").hover

        expect(page).to have_css "#{row_selector(1)}.highlighted-row"
      end

      in_table(0) do
        expect(page).not_to have_css "tr.highlighted-row"
      end
    end
  end
end

# The tables on a page, in render order. Each one is the element a record-selector controller is
# mounted on.
def in_table(position, &block)
  within all("[data-controller~='record-selector']")[position], &block
end
