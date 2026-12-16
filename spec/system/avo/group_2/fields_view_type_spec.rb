require "rails_helper"

RSpec.feature "Fields view types", type: :system do
  let(:project) { create :project, :with_files }

  after :each do
    Avo::Resources::Project.restore_items_from_backup
  end

  it "default" do
    Avo::Resources::Project.with_temporary_items do
      field :files, as: :files
    end

    visit "/admin/resources/projects/#{project.id}"

    files_wrapper = find('[data-resource-show-target="filesFilesWrapper"]')
    expect(files_wrapper).to have_selector("div.button-group", count: 1)

    button_group = files_wrapper.find("div.button-group")
    expect(button_group).to have_selector('a[data-control="view-type-toggle-list"][data-is-active="false"]', count: 1)
    expect(button_group).to have_selector('a[data-control="view-type-toggle-grid"][data-is-active="true"]', count: 1)

    project.files.each do |file|
      expect(page).not_to have_content(ActiveSupport::NumberHelper.number_to_human_size(file.byte_size))
    end
  end

  # https://github.com/avo-hq/avo/discussions/834#discussioncomment-14435596
  it "grid shows a portrait image whole, no taller than its column is wide" do
    project.files.attach(io: Rails.root.join("db", "seed_files", "portrait.jpg").open, filename: "portrait.jpg")
    Avo::Resources::Project.with_temporary_items do
      field :files, as: :files, view_type: :grid
    end

    visit "/admin/resources/projects/#{project.id}"

    tile = find("##{ActionView::RecordIdentifier.dom_id(project.files.last)}")
    size = page.evaluate_async_script(<<~JS, tile, tile.find("img"))
      const [tile, image, done] = arguments
      const measure = () => {
        const box = image.getBoundingClientRect()
        done({natural_ratio: image.naturalWidth / image.naturalHeight, ratio: box.width / box.height,
          height: box.height, column_width: tile.getBoundingClientRect().width})
      }
      image.complete && image.naturalWidth ? measure() : image.addEventListener("load", measure)
    JS

    expect(size["natural_ratio"]).to be < 1
    expect(size["ratio"]).to be_within(0.01).of(size["natural_ratio"])
    expect(size["height"]).to be <= size["column_width"] + 1
  end

  it "hide view type switcher" do
    Avo::Resources::Project.with_temporary_items do
      field :files, as: :files, hide_view_type_switcher: true
    end

    visit "/admin/resources/projects/#{project.id}"

    files_wrapper = find('[data-resource-show-target="filesFilesWrapper"]')
    expect(files_wrapper).to have_selector("div.button-group", count: 0)
  end

  it "list view and change to grid, delete works on both" do
    Avo::Resources::Project.with_temporary_items do
      field :files, as: :files, view_type: :list
    end

    visit "/admin/resources/projects/#{project.id}"

    files_wrapper = find('[data-resource-show-target="filesFilesWrapper"]')
    expect(files_wrapper).to have_selector("div.button-group", count: 1)

    button_group = files_wrapper.find("div.button-group")
    expect(button_group).to have_selector('a[data-control="view-type-toggle-list"][data-is-active="true"]', count: 1)
    expect(button_group).to have_selector('a[data-control="view-type-toggle-grid"][data-is-active="false"]', count: 1)

    project.files.each do |file|
      expect(page).to have_content(ActiveSupport::NumberHelper.number_to_human_size(file.byte_size))
    end

    destroy_path = "/admin/resources/projects/#{project.id}/active_storage_attachments/files/#{project.files.first.id}"
    accept_custom_alert do
      find("a[data-turbo-method='delete'][href='#{destroy_path}']").click
    end
    wait_for_loaded
    expect(page).to have_text("Attachment destroyed")

    find('a[data-control="view-type-toggle-grid"]').click

    expect(button_group).to have_selector('a[data-control="view-type-toggle-list"][data-is-active="false"]', count: 1)
    expect(button_group).to have_selector('a[data-control="view-type-toggle-grid"][data-is-active="true"]', count: 1)

    project.files.each do |file|
      expect(page).not_to have_content(ActiveSupport::NumberHelper.number_to_human_size(file.byte_size))
    end

    destroy_path = "/admin/resources/projects/#{project.id}/active_storage_attachments/files/#{project.files.last.id}"
    accept_custom_alert do
      find("a[data-turbo-method='delete'][href='#{destroy_path}']").trigger("click")
    end
    wait_for_loaded
    expect(page).to have_text("Attachment destroyed")
  end
end
