# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Searchable select field", type: :system do
  after do
    Avo::Resources::Volunteer.restore_items_from_backup
  end

  let!(:volunteer) { create :volunteer, event: create(:event), department: "legal", skills: ["writing"] }

  def volunteer_fields(&block)
    Avo::Resources::Volunteer.with_temporary_items(&block)
  end

  def box(id)
    find("[data-field-id='#{id}'] [data-controller='searchable-select']")
  end

  it "saves the option found by typing, among grouped options" do
    volunteer_fields { field :department, as: :select, searchable: true, grouped_options: Volunteer::DEPARTMENT_OPTIONS }
    visit "/admin/resources/volunteers/#{volunteer.to_param}/edit"
    stop_the_slide

    expect(box("department")).to have_css(".tagify__tag", text: "Legal")
    box("department").find(".tagify__tag-text").click
    box("department").find(".tagify__tag-text").send_keys([:control, "a"], "logi")
    expect(page).to have_css(".searchable-select__group", text: "Operations")
    expect(page).to have_css(".tagify__dropdown__item", count: 1)
    pick "Logistics"
    # The form's shortcut, from inside the box
    page.send_keys [:control, :enter]

    expect(page).to have_current_path "/admin/resources/volunteers/#{volunteer.to_param}"
    expect(volunteer.reload.department).to eq "logistics"
  end

  it "saves several picks, and drops the ones removed" do
    volunteer_fields { field :skills, as: :select, multiple: true, searchable: true, grouped_options: Volunteer::SKILLS_OPTIONS }
    visit "/admin/resources/volunteers/#{volunteer.to_param}/edit"
    stop_the_slide

    box("skills").find(".tagify__input").send_keys("program")
    pick "Programming"
    box("skills").find(".tagify__input").send_keys("transl")
    pick "Translation"
    box("skills").find(".tagify__tag", text: "Writing").find(".tagify__tag__removeBtn").click
    # Tagify tells the select about a removed pick a moment later.
    expect(box("skills")).to have_select(visible: :all, selected: ["Programming", "Translation"])
    save

    expect(volunteer.reload.skills).to match_array ["programming", "translation"]
  end

  it "empties a field that has a blank option, and only that one" do
    volunteer_fields { field :department, as: :select, searchable: true, include_blank: "None", options: {Legal: "legal", HR: "hr"} }
    visit "/admin/resources/volunteers/#{volunteer.to_param}/edit"
    box("department").find(".tagify__tag__removeBtn").click
    expect(box("department")).to have_select(visible: :all, selected: "None")
    save
    expect(volunteer.reload.department).to be_blank

    volunteer.update! department: "legal"
    volunteer_fields { field :department, as: :select, searchable: true, include_blank: false, options: {Legal: "legal", HR: "hr"} }
    visit "/admin/resources/volunteers/#{volunteer.to_param}/edit"
    expect(box("department")).to have_css(".tagify__tag", text: "Legal")
    expect(box("department")).to have_no_css(".tagify__tag__removeBtn")
    box("department").find(".tagify__tag-text").click
    box("department").find(".tagify__tag-text").send_keys([:control, "a"], :backspace, :tab)
    save
    expect(volunteer.reload.department).to eq "legal"
  end

  it "empties the select when the pick is removed right after the box is built" do
    volunteer_fields { field :department, as: :select, searchable: true, include_blank: "None", options: {Legal: "legal", HR: "hr"} }
    visit "/admin/resources/volunteers/#{volunteer.to_param}/edit"
    expect(box("department")).to have_css(".tagify__tag", text: "Legal")

    # A new option rebuilds the box
    page.execute_script <<~JS
      const box = document.querySelector("[data-field-id='department'] [data-controller='searchable-select']")
      box.querySelector("select").add(new Option("Finance", "finance"))
      setTimeout(() => box.querySelector(".tagify__tag__removeBtn").click())
    JS

    expect(box("department")).to have_no_css(".tagify__tag")
    expect(box("department")).to have_select(visible: :all, selected: "None")
  end

  it "changes nothing when text is typed and left without picking" do
    volunteer_fields do
      field :name, as: :text
      field :department, as: :select, searchable: true, include_blank: true, options: {Legal: "legal", HR: "hr"}
      field :skills, as: :select, multiple: true, searchable: true, grouped_options: Volunteer::SKILLS_OPTIONS
    end
    visit "/admin/resources/volunteers/#{volunteer.to_param}/edit"

    box("department").find(".tagify__tag-text").click
    page.send_keys "zz", :tab
    expect(box("department")).to have_css(".tagify__tag", text: "Legal")
    expect(box("department").find("select", visible: :all).value).to eq "legal"
    # That one Tab went on to the next field, and the pick is still a stop on the way back
    page.send_keys [:shift, :tab]
    expect(box("department")).to have_css(".tagify__tag:focus")

    box("skills").find(".tagify__input").click
    page.send_keys "program"
    expect(page).to have_css(".tagify__dropdown__item", text: "Programming")
    page.send_keys :tab
    expect(box("skills")).to have_css(".tagify__input", exact_text: "")
    expect(box("skills")).to have_no_css(":focus")
    save

    expect(volunteer.reload).to have_attributes(department: "legal", skills: ["writing"])
  end

  it "lists the first 500 of a longer list, and finds the rest by typing" do
    teams = (1..501).to_h { |number| ["Team #{number}", "team_#{number}"] }
    volunteer_fields { field :department, as: :select, searchable: true, include_blank: true, options: teams }
    visit "/admin/resources/volunteers/#{volunteer.to_param}/edit"

    box("department").find(".tagify__input").click
    expect(page).to have_css(".tagify__dropdown__item", count: 500)
    expect(page).to have_css(".tagify__dropdown footer", text: "Type to search.")

    page.send_keys "team 501"
    expect(page).to have_css(".tagify__dropdown__item", count: 1, text: "Team 501")
    expect(page).to have_no_css(".tagify__dropdown footer")

    # A list of exactly 500 is all there, so it does not say to type
    page.execute_script("document.querySelector(\"[data-field-id='department'] select\").lastElementChild.remove()")
    box("department").find(".tagify__input").click
    expect(page).to have_css(".tagify__dropdown__item", count: 500)
    expect(page).to have_no_css(".tagify__dropdown footer")
  end

  it "works from the keyboard when it already has a value, and leaves the page's keys alone after a pick" do
    volunteer_fields do
      field :name, as: :text
      field :department, as: :select, searchable: true, options: {Legal: "legal", HR: "hr", Logistics: "logistics"}
    end
    visit "/admin/resources/volunteers/#{volunteer.to_param}/edit"

    # A box that opens with a value leaves the focus, and with it the page's keys, where they were
    expect(box("department")).to have_css(".tagify__tag", text: "Legal")
    sleep 0.3
    expect(page).to have_no_css(".tagify__tag:focus")

    find("[data-field-id='name'] input").click
    page.send_keys :tab, "logi"
    expect(page).to have_css(".tagify__dropdown__item", count: 1)
    page.send_keys :down, :enter
    expect(box("department")).to have_css(".tagify__tag:focus", text: "Logistics")
    expect(page).to have_no_css(".tagify__dropdown")

    page.send_keys :enter, "hr", :escape
    expect(box("department")).to have_css(".tagify__tag:focus", text: "Logistics")

    page.send_keys :tab, :down, :enter
    expect(box("department")).to have_css(".tagify__tag", text: "Logistics")
  end

  it "follows a select that the app's own JavaScript refills or disables" do
    volunteer_fields { field :department, as: :select, searchable: true, options: {Legal: "legal", HR: "hr"} }
    visit "/admin/resources/volunteers/#{volunteer.to_param}/edit"
    stop_the_slide
    expect(box("department")).to have_css(".tagify__tag", text: "Legal")

    page.execute_script <<~JS
      window.select = document.querySelector("[data-field-id='department'] select")
      select.replaceChildren(new Option("Finance", "finance"), new Option("Logistics", "logistics"))
    JS
    expect(box("department")).to have_css(".tagify__tag", text: "Finance")
    box("department").find(".tagify__tag-text").click
    expect(page).to have_css(".tagify__dropdown__item", count: 2)
    pick "Logistics"
    expect(box("department")).to have_select(visible: :all, selected: "Logistics")

    page.execute_script("select.disabled = true")
    expect(box("department")).to have_css(".tagify[disabled]", text: "Logistics")
  end

  it "opens from its label" do
    volunteer_fields { field :skills, as: :select, multiple: true, searchable: true, grouped_options: Volunteer::SKILLS_OPTIONS }
    visit "/admin/resources/volunteers/#{volunteer.to_param}/edit"

    find("label", text: /skills/i).click

    expect(page).to have_css(".tagify__dropdown__item", text: "Programming")
  end

  it "lists the options above the modal of an action" do
    action = Class.new(Avo::BaseAction) do
      self.name = "Pick a team"
      self.standalone = true

      def fields = field(:team, as: :select, searchable: true, include_blank: true, options: {Legal: "legal", HR: "hr"})

      def handle(fields:, **) = succeed("Picked #{fields[:team]}")
    end
    stub_const("Avo::Actions::PickATeam", action)
    allow_any_instance_of(Avo::Resources::Volunteer).to receive(:actions) { |resource| resource.action Avo::Actions::PickATeam }

    visit "/admin/resources/volunteers"
    open_panel_action(action_name: "Pick a team")
    stop_the_slide
    find("[role=dialog] .tagify__input").send_keys("hr")
    pick "HR"
    # The modal's own shortcut, from inside the box
    page.send_keys [:control, :enter]

    expect(page).to have_text "Picked hr"
  end
end
