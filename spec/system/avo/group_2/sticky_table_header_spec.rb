require "rails_helper"

RSpec.describe "Sticky table header", type: :system do
  let(:table) { "[data-component-name='avo/view_types/table_component'] table" }

  before { page.current_window.resize_to(1200, 600) }
  after { page.current_window.resize_to(1400, 1024) }

  def rect(selector)
    page.evaluate_script("document.querySelector(#{selector.to_json}).getBoundingClientRect().toJSON()")
  end

  # Scrolls until the top of the element is `offset` pixels away from the top of the window.
  def scroll_to_offset(selector, offset)
    page.execute_script("window.scrollBy(0, document.querySelector(#{selector.to_json}).getBoundingClientRect().top - #{offset})")
  end

  # Layout settles a frame or two after a scroll. Capybara's synchronize only rescues StandardError, which a failed
  # expectation is not.
  def eventually
    timer = Capybara::Helpers.timer(expire_in: Capybara.default_max_wait_time)
    begin
      yield
    rescue RSpec::Expectations::ExpectationNotMetError
      raise if timer.expired?
      sleep 0.05
      retry
    end
  end

  # The cells, because browsers without single-axis scroll containers move those and leave the thead behind.
  def expect_pinned(table)
    # 1px of page, the card's border and its padding stay visible above it.
    eventually { expect(rect("#{table} thead th")["top"]).to be_within(0.5).of(rect(".breadcrumbs")["bottom"] + 6) }
  end

  describe "on an index page" do
    before { create_list :fish, 24 }

    it "keeps the column names below the breadcrumbs while the title scrolls away" do
      visit "/admin/resources/fish"
      scroll_to_offset("#{table} tbody tr:nth-child(10)", 300)

      expect_pinned(table)
      expect(rect(".header__title")["bottom"]).to be < 0
    end

    it "keeps the breadcrumbs where they are when the page starts to scroll" do
      visit "/admin/resources/fish"
      at_rest = rect(".breadcrumbs")["top"]
      page.execute_script("window.scrollTo(0, 300)")

      eventually { expect(rect(".header__title")["bottom"]).to be < 0 }
      expect(rect(".breadcrumbs")["top"]).to eq at_rest
    end

    it "keeps the select all checkbox and its message within reach" do
      visit "/admin/resources/fish?per_page=12"
      scroll_to_offset("#{table} tbody tr:nth-child(6)", 300)
      expect_pinned(table)

      # A coordinates click, so anything covering the pinned checkbox fails it.
      checkbox = rect("#{table} thead input[type=checkbox]")
      page.driver.browser.mouse.click(x: checkbox["x"] + 5, y: checkbox["y"] + 5)

      expect(page).to have_css("#{table} tbody input[type=checkbox]:checked", count: 12)
      expect(page).to have_text "records selected on this page"
      message = rect("[data-item-select-all-target='selectAllOverlay'] > div")
      expect(message["top"]).to be_between(rect(".breadcrumbs")["bottom"], rect("#{table} thead th")["bottom"])
    end

    it "scrolls a row reached with the keyboard clear of the header" do
      visit "/admin/resources/fish"
      find(table).send_keys(*([:down] * 12))
      scroll_to_offset("#{table} tbody tr:nth-child(12)", 130)
      find(table).send_keys(:up)

      eventually do
        expect(page).to have_css("#{table} tbody tr:nth-child(11).is-keyboard-focused", wait: 0)
        expect(rect("#{table} tbody tr:nth-child(11)")["top"]).to be >= rect("#{table} thead th")["bottom"]
      end
    end

    it "opens the filters panel over the column names" do
      visit "/admin/resources/users?view_type=table"
      find("[data-button='resource-filters']").click

      expect(page).to have_css(".filters__panel")
      eventually do
        panel = rect(".filters__panel")
        header = rect("#{table} thead th")
        expect(panel["bottom"]).to be > header["bottom"]
        x, y = panel["left"] + 40, header["top"] + header["height"] / 2
        expect(page.evaluate_script("document.elementFromPoint(#{x}, #{y}).closest('.filters__panel') !== null")).to be true
      end
    end

    it "lets the column names scroll away when turned off" do
      allow(Avo.configuration).to receive(:sticky_table_headers).and_return(false)

      visit "/admin/resources/fish"
      scroll_to_offset("#{table} tbody tr:nth-child(10)", 300)

      expect(rect("#{table} thead th")["bottom"]).to be < 0
    end
  end

  it "keeps each column name above its values when a wide table scrolls sideways" do
    create_list :user, 24
    page.current_window.resize_to(700, 600)
    visit "/admin/resources/users?view_type=table"
    scroll_to_offset("#{table} tbody tr:nth-child(10)", 300)
    expect_pinned(table)

    page.execute_script("document.querySelector(\"#{table}\").parentElement.scrollLeft = 200")

    eventually { expect(rect(table)["left"]).to be < 0 }
    expect_pinned(table)
    expect(rect("#{table} thead th:nth-child(4)")["left"]).to be_within(1).of(rect("#{table} tbody tr:nth-child(10) td:nth-child(4)")["left"])
  end

  it "keeps the column names pinned in browsers that cannot stick them from inside a sideways scroller" do
    create_list :user, 24
    page.driver.browser.page.evaluate_on_new_document("CSS.supports = () => false")
    page.current_window.resize_to(700, 600)
    visit "/admin/resources/users?view_type=table"
    expect(page).to have_no_css(".sticky-table--native")
    scroll_to_offset("#{table} tbody tr:nth-child(10)", 300)

    expect_pinned(table)

    # A short window, so the page can scroll the table's last rows under the breadcrumbs.
    page.current_window.resize_to(700, 180)
    scroll_to_offset(table, 90 - rect(table)["height"])
    expect(rect(table)["bottom"]).to be < 116
    eventually { expect(rect("#{table} thead th")["bottom"]).to be_within(1).of(rect(table)["bottom"]) }
  end

  it "pins the header of the table beside a map" do
    create_list :city, 24
    visit "/admin/resources/cities"
    scroll_to_offset("#{table} tbody tr:nth-child(10)", 300)

    expect_pinned(table)
  end

  describe "on association tables" do
    let(:project) { create :project }
    let(:comments) { "turbo-frame[id^='has_many_field_show_comments'] #{table}" }
    let(:reviews) { "turbo-frame[id^='has_many_field_show_reviews'] #{table}" }

    before do
      create_list :comment, 8, commentable: project
      create_list :review, 8, reviewable: project
      visit "/admin/resources/projects/#{project.to_param}"
      [comments, reviews].each do |association_table|
        frame = association_table.split.first
        expect(page).to have_css(frame)
        scroll_to_offset(frame, 200)
        expect(page).to have_css(association_table)
      end
    end

    it "takes each header away with its own table" do
      scroll_to_offset("#{comments} tbody tr:nth-child(4)", 200)
      expect_pinned(comments)

      scroll_to_offset("#{reviews} tbody tr:nth-child(4)", 200)
      expect_pinned(reviews)
      expect(rect("#{comments} thead th")["bottom"]).to be <= rect(comments)["bottom"] + 1
    end

    it "scrolls a control reached with Shift+Tab clear of the header" do
      scroll_to_offset("#{comments} tbody tr:nth-child(4)", 130)
      expect_pinned(comments)

      page.execute_script("document.querySelector(\"#{comments} tbody tr:nth-child(4) a\").focus({preventScroll: true})")
      page.driver.browser.keyboard.type([:shift, :tab])

      eventually do
        focused = page.evaluate_script("document.activeElement.closest('tbody tr') && document.activeElement.getBoundingClientRect().toJSON()")
        expect(focused).to be_present, "focus left the table's rows"
        expect(focused["top"]).to be >= rect("#{comments} thead th")["bottom"]
      end
    end
  end
end
