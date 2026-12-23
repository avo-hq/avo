require "rails_helper"

# avo-hq/avo#1112
RSpec.describe "Inline edit", type: :system do
  let!(:project) { create :project, name: "Apollo", stage: "Idea", country: "RO" }

  before { allow_any_instance_of(Avo::Resources::Project).to receive(:inline_edit).and_return(true) }

  def cell(field)
    find("tr[data-record-id='#{project.to_param}'] td[data-field-id='#{field}']")
  end

  def open_editor(field)
    cell(field).hover
    cell(field).find(".inline-edit-cell__trigger").click
    # Keys typed before the input takes the focus go to the page.
    expect(page).to have_css(".inline-edit form :focus")
  end

  def save = find(".inline-edit button[aria-label='Save']").click

  it "saves with Enter and leaves the admin on the list, with the row checked as it was" do
    visit "/admin/resources/projects?page=1"
    find("tr[data-record-id='#{project.to_param}'] input[type='checkbox']").check
    open_editor :name

    page.driver.browser.keyboard.type([:ctrl, "a"], "Gemini", :enter)

    expect(page).to have_no_css(".inline-edit")
    expect(cell(:name)).to have_text("Gemini")
    expect(project.reload.name).to eq "Gemini"
    expect(page).to have_current_path("/admin/resources/projects?page=1")
    expect(page).to have_css("tr.selected-row input[type='checkbox']:checked")
    expect(page.evaluate_script("document.activeElement.getAttribute('aria-label')")).to eq "Edit Name"
  end

  it "puts the pencil right after the value, with a copy icon or without one" do
    visit "/admin/resources/projects"

    # The name can be copied, the country cannot, and the stage is a badge.
    gaps = %w[name country stage].map do |field|
      page.evaluate_script(<<~JS)
        (() => {
          const pencil = document.querySelector("td[data-field-id='#{field}'] .inline-edit-cell__trigger")
          return pencil.getBoundingClientRect().left - pencil.previousElementSibling.getBoundingClientRect().right
        })()
      JS
    end

    expect(gaps).to all(be_within(1).of(6))
  end

  it "names the field in the pencil's tooltip, and hides it once the editor opens" do
    visit "/admin/resources/projects"
    cell(:name).hover.find(".inline-edit-cell__trigger").hover
    expect(page).to have_css(".tippy-box", text: "Edit Name")

    open_editor :name
    expect(page).to have_no_css(".tippy-box", text: "Edit Name")
  end

  it "closes with Esc and changes nothing" do
    visit "/admin/resources/projects"
    open_editor :name
    page.driver.browser.keyboard.type("Typed", :escape)

    expect(page).to have_no_css(".inline-edit")
    expect(cell(:name)).to have_text("Apollo")
    expect(page.evaluate_script("document.activeElement.getAttribute('aria-label')")).to eq "Edit Name"
  end

  it "shows why a save was refused, then saves the corrected value" do
    visit "/admin/resources/projects"
    open_editor :name
    fill_in "project[name]", with: ""
    save

    expect(page).to have_css(".inline-edit .field-wrapper__error", text: "Name can't be blank")

    fill_in "project[name]", with: "Mercury"
    save

    expect(cell(:name)).to have_text("Mercury")
    expect(page).to have_no_css(".inline-edit")
  end

  it "edits one cell at a time, and a click inside the editor does not open the record" do
    visit "/admin/resources/projects"
    open_editor :country
    open_editor :stage

    expect(page).to have_css(".inline-edit", count: 1)
    find(".inline-edit").click(x: 2, y: 2)
    expect(page).to have_current_path("/admin/resources/projects")

    select "done", from: "project[stage]"
    save

    expect(cell(:stage)).to have_text(/done/i)
    expect(project.reload.stage).to eq "Done"
  end

  it "keeps a checked row selected under its new id when the edit changes its slug" do
    allow_any_instance_of(Avo::Resources::Post).to receive(:inline_edit).and_return(true)
    post = create :post, name: "Old name"
    visit "/admin/resources/posts?view_type=table"
    find("tr[data-record-id='#{post.to_param}'] input[type='checkbox']").check
    find("tr[data-record-id='#{post.to_param}'] td[data-field-id='name']").hover.find(".inline-edit-cell__trigger").click
    fill_in "post[name]", with: "New name"
    save

    expect(page).to have_css("tr.selected-row td[data-field-id='name']", text: "New name")
    expect(JSON.parse(find("[data-selected-resources-name='posts']")["data-selected-resources"])).to eq [post.reload.to_param]
  end

  it "reloads the list when the field can no longer be edited" do
    visit "/admin/resources/projects"
    allow_any_instance_of(Avo::Resources::Project).to receive(:inline_edit).and_return(false)
    cell(:name).hover
    cell(:name).find(".inline-edit-cell__trigger").click

    expect(page).to have_no_css(".inline-edit-cell__trigger", visible: :all)
    expect(page).to have_no_css(".inline-edit")
    expect(cell(:name)).to have_text("Apollo")
  end

  # avo-hq/avo#3495
  describe "on the Show page" do
    def value(field) = find("[data-field-id='#{field}'] .inline-edit-cell")

    def top(field) = value(field).evaluate_script("this.getBoundingClientRect().top")

    # Scrolls once the editor is open, because hovering the field scrolls the page too.
    def save_scrolled_to(field, scroll, typed)
      value(field).hover.find(".inline-edit-cell__trigger").click
      expect(page).to have_css(".inline-edit form :focus")
      page.execute_script("window.scrollTo(0, #{scroll})")
      top(field).tap { page.driver.browser.keyboard.type([:ctrl, "a"], typed, :enter) }
    end

    it "saves a value, updates the title, and keeps the field where it was" do
      visit "/admin/resources/projects/#{project.to_param}"
      before = save_scrolled_to(:name, 200, "Gemini")

      expect(page).to have_css(".breadcrumbs", text: "Gemini")
      expect(page).to have_text("Project was successfully updated")
      expect(page).to have_css("[data-field-id='name'] .inline-edit-cell__trigger:focus")
      expect(page.evaluate_script("window.scrollY")).to eq 200
      expect(top(:name)).to be_within(1).of(before)
    end

    it "keeps a field in place that loads after the rest of the page" do
      Avo::Resources::Project.with_temporary_items do
        12.times { |i| field(:"line_#{i}", as: :text) { "Line" } }
        tabs do
          tab title: "Lazy", lazy_load: true do
            panel do
              card do
                12.times { |i| field(:"more_#{i}", as: :text) { "More" } }
                field :country, as: :text
              end
            end
          end
        end
      end

      visit "/admin/resources/projects/#{project.to_param}"
      page.execute_script("window.scrollTo(0, document.body.scrollHeight)")
      before = save_scrolled_to(:country, "document.body.scrollHeight", "FR")

      expect(page).to have_css("[data-field-id='country'] .inline-edit-cell__trigger:focus")
      expect(value(:country)).to have_text("FR")
      expect(page.evaluate_script("window.scrollY")).to be > 0
      expect(top(:country)).to be_within(1).of(before)
    ensure
      Avo::Resources::Project.restore_items_from_backup
    end

    it "does not reload the page the user has gone to before the save ends" do
      other = create :project, name: "Voyager"
      other_page_loaded = Queue.new
      allow_any_instance_of(Project).to receive(:save!).and_wrap_original do |save, *args|
        other_page_loaded.pop
        save.call(*args)
      end
      visit "/admin/resources/projects/#{project.to_param}"
      value(:name).hover.find(".inline-edit-cell__trigger").click
      expect(page).to have_css(".inline-edit form :focus")
      page.driver.browser.keyboard.type([:ctrl, "a"], "Gemini", :enter)
      page.execute_script("Turbo.visit('/admin/resources/projects/#{other.to_param}')")
      expect(page).to have_css(".breadcrumbs", text: "Voyager")
      page.execute_script("document.body.dataset.sameBody = true")
      other_page_loaded << true

      Timeout.timeout(5) { sleep 0.1 until project.reload.name == "Gemini" }
      sleep 1.5
      expect(page).to have_css("body[data-same-body]", wait: 0)
    end

    it "comes back to the copy of a field that was edited, in a tab that loads on a click" do
      Avo::Resources::Project.with_temporary_items do
        8.times { |i| field(:"line_#{i}", as: :text) { "Line" } }
        tabs do
          tab(title: "Loaded") { panel { card { field :country, as: :text } } }
          tab(title: "Manual", loading: :manual) { panel { card { field :country, as: :text } } }
        end
      end

      visit "/admin/resources/projects/#{project.to_param}"
      find("button, a", text: "Manual", match: :first).click
      click_on "Load Manual"
      before = save_scrolled_to(:country, "document.body.scrollHeight", "FR")

      expect(page).to have_css("[data-field-id='country'] .inline-edit-cell__trigger:focus")
      expect(value(:country)).to have_text("FR")
      expect(top(:country)).to be_within(1).of(before)
    ensure
      Avo::Resources::Project.restore_items_from_backup
    end
  end
end
