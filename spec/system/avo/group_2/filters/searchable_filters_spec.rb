# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Searchable filters", type: :system do
  def filter_control(name)
    find("[data-filter-name='#{name}']")
  end

  def type_in(name, text)
    filter_control(name).find(".tagify__input").send_keys(text)
  end

  def open_filters
    stop_the_slide
    open_filters_menu
  end

  describe "a select filter with its own search" do
    let!(:ana) { create :user, first_name: "Ana", last_name: "Ruiz", email: "ana@example.com" }
    let!(:bogdan) { create :user, first_name: "Bogdan", last_name: "Pop", email: "bogdan@example.com" }
    let!(:ana_post) { create :post, name: "Written by Ana", user: ana }
    let!(:bogdan_post) { create :post, name: "Written by Bogdan", user: bogdan }

    it "finds an option, applies it on the pick, swaps it for another, and clears it" do
      visit "/admin/resources/posts?view_type=table"
      open_filters

      type_in "Author", "rui"
      expect(page).to have_css(".tagify__dropdown__item", count: 1)
      pick "Ana Ruiz"
      wait_for_loaded

      expect(page).to have_text "Written by Ana"
      expect(page).not_to have_text "Written by Bogdan"

      open_filters
      expect(filter_control("Author")).to have_css(".tagify__tag", text: "Ana Ruiz")

      filter_control("Author").find(".tagify__tag-text").click
      filter_control("Author").find(".tagify__tag-text").send_keys([:control, "a"], "pop")
      expect(page).to have_css(".tagify__dropdown__item", count: 1)
      pick "Bogdan Pop"
      wait_for_loaded

      expect(page).to have_text "Written by Bogdan"
      expect(page).not_to have_text "Written by Ana"

      open_filters
      filter_control("Author").find(".tagify__tag__removeBtn").click
      wait_for_loaded

      expect(page).to have_text "Written by Ana"
      expect(page).to have_text "Written by Bogdan"
    end

    it "is still a search box on a lazy index, after the table loaded again" do
      allow(Avo::Resources::Post).to receive(:index_view_loading).and_return(:lazy)
      visit "/admin/resources/posts?view_type=table"
      open_filters
      type_in "Author", "rui"
      pick "Ana Ruiz"
      expect(page).to have_no_text "Written by Bogdan"

      open_filters
      expect(filter_control("Author")).to have_css(".tagify__tag", text: "Ana Ruiz")
    end
  end

  it "shows an option's markup as text, in the list and in the pick" do
    label = %(R&D <img src onerror="window.payloadRan = true">)
    allow_any_instance_of(Avo::Filters::PostAuthorFilter).to receive(:search_options).and_return({label => {1 => label}})
    allow_any_instance_of(Avo::Filters::PostAuthorFilter).to receive(:selected_options).and_return({1 => label})

    visit "/admin/resources/posts?view_type=table"
    open_filters
    type_in "Author", "r"
    expect(page).to have_css(".searchable-select__group", exact_text: label)
    pick label
    wait_for_loaded

    open_filters
    expect(filter_control("Author")).to have_css(".tagify__tag-text", exact_text: label)
    filter_control("Author").find(".tagify__tag-text").click
    expect(page).to have_css(".tagify__dropdown__item", exact_text: label)
    # The image's error event fires a moment after its markup is parsed
    sleep 0.5
    expect(page.evaluate_script("window.payloadRan")).to be_nil
  end

  describe "while a search is on its way" do
    let!(:bogdan) { create :user, first_name: "Bogdan", last_name: "Pop", email: "bogdan@example.com" }

    before do
      visit "/admin/resources/posts?view_type=table"
      open_filters
    end

    it "lets Tab leave the field, and keeps the list closed" do
      type_in "Author", "bog"
      page.send_keys :tab
      # Longer than the debounce and the request
      sleep 1

      expect(page).to have_no_css(".tagify__dropdown")
      expect(filter_control("Author")).to have_no_css(".tagify__input:focus")
    end

    it "lists nothing from the last search" do
      allow_any_instance_of(Avo::Filters::PostAuthorFilter).to receive(:search_options).and_wrap_original do |original, query|
        sleep 1
        original.call(query)
      end
      filter_control("Author").find(".tagify__input").click
      expect(page).to have_css(".tagify__dropdown__item", minimum: 2)

      page.send_keys "b"
      sleep 0.3
      expect(page).to have_no_css(".tagify__dropdown__item", wait: 0)
      expect(page).to have_css(".tagify__dropdown__item", count: 1, text: bogdan.name)
    end

    it "keeps what was typed when Enter comes before the results" do
      filter_control("Author").find(".tagify__input").send_keys("bog", :enter)
      expect(page).to have_css(".tagify__dropdown__item", text: bogdan.name, count: 1)

      filter_control("Author").find(".tagify__input").send_keys(:enter)
      wait_for_loaded
      open_filters if page.has_no_css?(".filters__panel")
      expect(filter_control("Author")).to have_css(".tagify__tag", text: bogdan.name)
    end

    it "searches for pasted text" do
      25.times { |i| create :user, first_name: "Aaron", last_name: "A#{i}" }
      zed = create :user, first_name: "Zed", last_name: "Zimmer"

      filter_control("Author").find(".tagify__input").click
      page.execute_script(<<~JS)
        const data = new DataTransfer()
        data.setData("text/plain", "zimmer")
        document.activeElement.dispatchEvent(new ClipboardEvent("paste", {clipboardData: data, bubbles: true, cancelable: true}))
      JS

      expect(page).to have_css(".tagify__dropdown__item", text: zed.name)
    end
  end

  it "shows what is applied after going back" do
    visit "/admin/resources/volunteers"
    open_filters
    type_in "Searchable skills", "program"
    pick "Programming"
    click_on "Filter by Searchable skills"
    wait_for_loaded
    page.go_back

    # Turbo brings the page back with its filters still open
    expect(filter_control("Searchable skills")).to have_no_css(".tagify__tag")
  end

  it "picks two values that differ only by case" do
    allow_any_instance_of(Avo::Filters::VolunteerSearchableSkillsFilter).to receive(:options)
      .and_return({"US" => "United States", "us" => "Unsorted"})

    visit "/admin/resources/volunteers"
    open_filters
    type_in "Searchable skills", "uni"
    pick "United States"
    type_in "Searchable skills", "uns"
    pick "Unsorted"
    expect(filter_control("Searchable skills")).to have_css(".tagify__tag", count: 2)

    click_on "Filter by Searchable skills"
    wait_for_loaded
    open_filters if page.has_no_css?(".filters__panel")
    expect(filter_control("Searchable skills").all(".tagify__tag").map(&:text)).to eq ["United States", "Unsorted"]
  end

  it "says so when the search finds nothing" do
    visit "/admin/resources/posts?view_type=table"
    open_filters
    type_in "Author", "nobody"

    expect(page).to have_css(".searchable-select__empty", text: "No options available")
  end

  describe "a multiple select filter with loaded options" do
    let!(:event) { create :event }
    let!(:writer) { create :volunteer, event:, name: "Wanda Writer", skills: ["writing"] }
    let!(:developer) { create :volunteer, event:, name: "Dan Developer", skills: ["programming"] }
    let!(:speaker) { create :volunteer, event:, name: "Sam Speaker", skills: ["public_speaking"] }

    it "narrows the grouped options, and applies the picks left when the button is clicked" do
      visit "/admin/resources/volunteers"
      open_filters

      type_in "Searchable skills", "speak"
      expect(page).to have_css(".searchable-select__group", text: "Communication Skills")
      expect(page).to have_css(".tagify__dropdown__item", count: 1)
      pick "Public Speaking"

      type_in "Searchable skills", "writ"
      pick "Writing"

      # Tagify would take the label of a picked option for another value
      type_in "Searchable skills", "Public Speaking"
      filter_control("Searchable skills").find(".tagify__input").send_keys(:enter)
      expect(filter_control("Searchable skills")).to have_css(".tagify__tag", count: 2)

      # Removing a tag keeps the panel open, although the tag is gone by the time the click reaches the page
      filter_control("Searchable skills").find(".tagify__tag", text: "Public Speaking").find(".tagify__tag__removeBtn").click
      expect(filter_control("Searchable skills")).to have_css(".tagify__tag", count: 1)

      click_on "Filter by Searchable skills"
      wait_for_loaded

      expect(page).to have_text "Wanda Writer"
      expect(page).not_to have_text "Dan Developer"
      expect(page).not_to have_text "Sam Speaker"
    end
  end
end
