# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Searchable filters", type: :system do
  def filter_control(name)
    find("[data-controller='searchable-filter'][data-filter-name='#{name}']")
  end

  def type_in(name, text)
    filter_control(name).find(".tagify__input").send_keys(text)
  end

  def pick(text)
    find(".tagify__dropdown__item", text: text).click
  end

  # The list slides open, and a click aimed at an option lands beside it until the slide ends.
  def open_filters
    page.execute_script("document.head.insertAdjacentHTML('beforeend', '<style>.tagify__dropdown__wrapper { transition: none !important; transform: none !important; max-height: 300px !important; }</style>')")
    open_filters_menu
  end

  describe "a select filter with its own search" do
    let!(:ana) { create :user, first_name: "Ana", last_name: "Ruiz" }
    let!(:bogdan) { create :user, first_name: "Bogdan", last_name: "Pop" }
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
  end

  it "shows an option's markup as text, in the list and in the pick" do
    label = %(R&D <img src onerror="window.payloadRan = true">)
    allow_any_instance_of(Avo::Filters::PostAuthorFilter).to receive(:search_options).and_return({label => {1 => label}})
    allow_any_instance_of(Avo::Filters::PostAuthorFilter).to receive(:selected_options).and_return({1 => label})

    visit "/admin/resources/posts?view_type=table"
    open_filters
    type_in "Author", "r"
    expect(page).to have_css(".filters-search__group", exact_text: label)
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

  it "says so when the search finds nothing" do
    visit "/admin/resources/posts?view_type=table"
    open_filters
    type_in "Author", "nobody"

    expect(page).to have_css(".filters-search__empty", text: "No options available")
  end

  describe "a multiple select filter with loaded options" do
    let!(:event) { create :event }
    let!(:writer) { create :volunteer, event:, name: "Wanda Writer", skills: ["writing"] }
    let!(:developer) { create :volunteer, event:, name: "Dan Developer", skills: ["programming"] }
    let!(:speaker) { create :volunteer, event:, name: "Sam Speaker", skills: ["public_speaking"] }

    it "narrows the grouped options, and applies the picks left when the button is clicked" do
      visit "/admin/resources/volunteers"
      open_filters

      type_in "Searchable skills", "program"
      expect(page).to have_css(".filters-search__group", text: "Technical Skills")
      expect(page).to have_css(".tagify__dropdown__item", count: 1)
      pick "Programming"

      type_in "Searchable skills", "writ"
      pick "Writing"

      # Removing a tag keeps the panel open, although the tag is gone by the time the click reaches the page
      filter_control("Searchable skills").find(".tagify__tag", text: "Programming").find(".tagify__tag__removeBtn").click
      expect(filter_control("Searchable skills")).to have_css(".tagify__tag", count: 1)

      click_on "Filter by Searchable skills"
      wait_for_loaded

      expect(page).to have_text "Wanda Writer"
      expect(page).not_to have_text "Dan Developer"
      expect(page).not_to have_text "Sam Speaker"
    end
  end
end
