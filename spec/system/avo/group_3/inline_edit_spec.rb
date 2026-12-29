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

  def hold_saves
    Queue.new.tap do |save_may_end|
      allow_any_instance_of(Project).to receive(:save!).and_wrap_original do |save, *args|
        save_may_end.pop
        save.call(*args)
      end
    end
  end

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

  it "keeps the form open while a save runs, so a refusal is seen" do
    save_may_end = hold_saves
    visit "/admin/resources/projects"
    open_editor :name
    page.driver.browser.keyboard.type([:ctrl, "a"], :backspace, :enter)
    expect(page).to have_css(".inline-edit form[aria-busy]")
    page.driver.browser.keyboard.type(:escape)
    cell(:stage).hover.find(".inline-edit-cell__trigger").click
    expect(page).to have_css(".inline-edit", count: 1)
    save_may_end << true

    expect(page).to have_css(".inline-edit .field-wrapper__error", text: "Name can't be blank")
    expect(page).to have_css(".inline-edit form :focus")
    page.driver.browser.keyboard.type(:escape)
    expect(page).to have_no_css(".inline-edit")
    expect(cell(:name)).to have_text("Apollo")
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
    def row(field) = find(".inline-edit-row[data-field-id='#{field}']")

    def open_row(field)
      row(field).hover.find(".inline-edit-cell__trigger").click
      expect(page).to have_css(".inline-edit-form form :focus")
    end

    def type(*keys) = page.driver.browser.keyboard.type(*keys)

    before { visit "/admin/resources/projects/#{project.to_param}" }

    it "turns the row into the field's form, then back into the row with the saved value" do
      page.execute_script("document.body.dataset.sameBody = true")
      open_row :name

      expect(page).to have_no_css(".inline-edit-row[data-field-id='name']")
      expect(find(".inline-edit-form")).to have_css(".field-wrapper__label", text: "Name")
      expect(page).to have_field("project[name]", with: "Apollo")

      type([:ctrl, "a"], "Gemini", :enter)

      expect(row(:name)).to have_text("Gemini")
      expect(page).to have_no_css(".inline-edit-form")
      expect(page).to have_text("Project was successfully updated")
      expect(page).to have_css(".breadcrumbs", text: "Gemini")
      expect(page).to have_css(".header__title", text: "Gemini")
      expect(page).to have_css("[data-field-id='name'] .inline-edit-cell__trigger:focus")
      expect(page).to have_css("body[data-same-body]")
    end

    it "gives the row back unchanged on Esc and on the x" do
      open_row :name
      type("Typed", :escape)
      expect(row(:name)).to have_text("Apollo")
      expect(page).to have_css("[data-field-id='name'] .inline-edit-cell__trigger:focus")

      open_row :name
      find(".inline-edit-form button[aria-label='Cancel']").click
      expect(row(:name)).to have_text("Apollo")
      expect(page).to have_no_css(".inline-edit-form")
    end

    it "shows why a save was refused, then saves the corrected value" do
      open_row :name
      type([:ctrl, "a"], :backspace, :enter)
      expect(page).to have_css(".inline-edit-form .field-wrapper__error", text: "Name can't be blank")

      fill_in "project[name]", with: "Mercury"
      find(".inline-edit-form button[aria-label='Save']").click
      expect(row(:name)).to have_text("Mercury")
    end

    it "edits one row at a time" do
      open_row :name
      open_row :country

      expect(page).to have_css(".inline-edit-form", count: 1)
      expect(row(:name)).to have_text("Apollo")
    end

    it "keeps the form open while a save runs, so a refusal is seen" do
      save_may_end = hold_saves
      open_row :name
      type([:ctrl, "a"], :backspace, :enter)
      expect(page).to have_css(".inline-edit-form form[aria-busy]")
      type(:escape)
      row(:country).hover.find(".inline-edit-cell__trigger").click
      expect(page).to have_css(".inline-edit-form", count: 1)
      save_may_end << true

      expect(page).to have_css(".inline-edit-form .field-wrapper__error", text: "Name can't be blank")
      expect(page).to have_css(".inline-edit-form form :focus")
      type(:escape)
      expect(row(:name)).to have_text("Apollo")
    end

    it "gives the form the width of its row" do
      Avo::Resources::Project.with_temporary_items do
        field :name, as: :text, width: 50
        field :country, as: :text, width: 50
      end
      visit "/admin/resources/projects/#{project.to_param}"
      width = row(:name).evaluate_script("this.offsetWidth")
      open_row :name

      expect(find(".inline-edit-form").evaluate_script("this.offsetWidth")).to eq width
      expect(find(".inline-edit-form .field-wrapper").evaluate_script("this.offsetWidth")).to be > width / 2
    ensure
      Avo::Resources::Project.restore_items_from_backup
    end

    it "has the row, not an empty space, when the user comes back to a page left mid-edit" do
      open_row :name
      page.execute_script("Turbo.visit('/admin/resources/projects')")
      expect(page).to have_css("tr[data-record-id='#{project.to_param}']")
      page.go_back

      expect(row(:name)).to have_text("Apollo")
    end

    it "leaves alone the page the user has gone to before the save ends" do
      other = create :project, name: "Voyager"
      other_page_loaded = Queue.new
      allow_any_instance_of(Project).to receive(:save!).and_wrap_original do |save, *args|
        other_page_loaded.pop
        save.call(*args)
      end
      open_row :name
      type([:ctrl, "a"], "Gemini", :enter)
      page.execute_script("Turbo.visit('/admin/resources/projects/#{other.to_param}')")
      expect(page).to have_css(".breadcrumbs", text: "Voyager")
      other_page_loaded << true

      Timeout.timeout(5) { sleep 0.1 until project.reload.name == "Gemini" }
      sleep 1
      expect(row(:name)).to have_text("Voyager")
      expect(page).to have_css(".breadcrumbs", text: "Voyager")
    end
  end
end
