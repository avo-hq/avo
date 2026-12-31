require "rails_helper"

RSpec.describe "Index table rows", type: :system do
  let!(:fishes) { create_list :fish, 72 }

  # Moves the first row down one place at a time, as a drag to reorder does, and counts the elements the browser
  # restyles, as reported by Chrome's trace.
  def elements_restyled_per_move(per_page)
    visit "/admin/resources/fish?per_page=#{per_page}"
    expect(page).to have_selector "tbody tr.table-row", count: per_page

    trace = page.driver.browser.page.tracing.record(trace_config: {includedCategories: ["devtools.timeline"], excludedCategories: ["*"]}) do
      page.evaluate_script(<<~JS)
        (() => {
          const row = document.querySelector("tbody tr.table-row")
          for (let move = 0; move < 5; move++) {
            row.parentElement.insertBefore(row, row.nextElementSibling.nextElementSibling)
            document.body.offsetHeight
          }
        })()
      JS
    end

    JSON.parse(trace)["traceEvents"].select { |event| event["name"] == "UpdateLayoutTree" }.sum { |event| event.dig("args", "elementCount").to_i } / 5.0
  end

  it "restyles only the rows around a moved row, not every row of the table" do
    short_table = elements_restyled_per_move(12)
    long_table = elements_restyled_per_move(72)

    # Zero means the trace no longer reports restyles, which would pass the comparison below without measuring.
    expect([short_table, long_table]).to all(be > 0)
    expect((long_table - short_table) / (72 - 12)).to be < 10
  end
end
