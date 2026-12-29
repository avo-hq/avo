require "rails_helper"

RSpec.describe "Tags", type: :system do
  describe "acts_as_taggable" do
    let!(:post) { create :post, tag_list: [] }

    context "show" do
      let(:path) { "/admin/resources/posts/#{post.to_param}" }

      it "shows empty state" do
        visit path

        expect(find_field_value_element("tags")).to have_text empty_dash
      end

      it "shows filled state" do
        post.tag_list = ["some", "tags", "here", "and", "there"]
        post.save

        visit path

        expect(find_field_value_element("tags")).not_to have_text empty_dash
        expect(find_field_value_element("tags")).not_to have_text "some tags here and there"
      end
    end

    context "index" do
      let(:path) { "/admin/resources/posts?view_type=table" }

      it "shows empty state" do
        visit path

        # sleep 10
        expect(field_element_by_resource_id("tags", post.slug)).to have_text empty_dash
      end

      it "shows filled state" do
        post.tag_list = ["some", "tags", "here", "and", "there"]
        post.save

        visit path

        field_element = field_element_by_resource_id("tags", post.slug)

        expect(field_element).not_to have_text empty_dash
        expect(field_element).not_to have_text "some tags here ..."

        field_element.find('[data-target="tag-component"]', text: "...").hover
        expect(page).to have_text "2 more items"
      end
    end

    context "edit" do
      let(:path) { "/admin/resources/posts/#{post.to_param}/edit" }
      let(:tag_input) { tags_element(find_field_value_element("tags")) }
      let(:input_textbox) { 'span[contenteditable][data-placeholder="add some tags"]' }

      it "shows empty state" do
        visit path

        expect(find_field_value_element("tags")).to have_selector "tags.tagify"
        expect(tag_input).not_to have_selector "tag"
      end

      it "shows filled state" do
        post.tag_list = ["some", "tags", "here", "and", "there"]
        post.save

        visit path

        expect(tag_input).to have_selector "tag", count: 5
        expect(tag_input).to have_selector input_textbox
      end

      it "adds a tag" do
        post.tag_list = ["some", "tags", "here", "and", "there"]
        post.save

        visit path

        tag_input.find(input_textbox).click
        tag_input.find(input_textbox).set("one, two, five,")
        sleep 0.3

        save

        expect(post.reload.tag_list.sort).to eq ["1", "2"].sort
      end
    end

    context "new" do
      it "keeps acts as taggable tags on validation errors" do
        visit avo.new_resources_post_path

        add_tag(field: :tags, tag: "one")
        add_tag(field: :tags, tag: "two")
        add_tag(field: :tags, tag: "five")

        save

        expect(page).to have_text("Name can't be blank")
        expect(page.all(".tagify__tag-text").map(&:text)).to eq ["one", "two"]
      end
    end
  end

  describe "removing a tag that is also a suggestion (#3564)" do
    let(:tag_input) { tags_element(find_field_value_element("tags")) }

    after do
      Avo::Resources::Post.restore_items_from_backup
    end

    it "lists the removed tag once in the suggestions" do
      Avo::Resources::Post.with_temporary_items do
        field :tags, as: :tags, acts_as_taggable_on: :tags, suggestions: ["Coaster", "Dark Ride", "Flat Ride"]
      end
      post = create :post, tag_list: ["Dark Ride"]

      visit avo.edit_resources_post_path(post)

      tag_input.find("span[contenteditable]").click

      tag_input.find("tag", text: "Dark Ride").find(".tagify__tag__removeBtn").click
      expect(page).to have_css(".tagify__dropdown__item", exact_text: "Dark Ride")

      expect(page.all(".tagify__dropdown__item").map(&:text)).to eq ["Coaster", "Dark Ride", "Flat Ride"]
    end
  end

  describe "without acts_as_taggable" do
    let(:course) { create :course, skills: [] }
    let(:path) { "/admin/resources/courses/#{course.id}/edit" }
    let(:tag_input) { tags_element(find_field_value_element("skills")) }
    let(:input_textbox) { 'span[contenteditable][data-placeholder="Skills"]' }

    it "adds skills" do
      course.skills = ["some", "skills"]
      course.save

      visit path

      tag_input.find(input_textbox).click
      tag_input.find(input_textbox).set("one, two, three,")
      sleep 0.3

      save

      expect(course.reload.skills.sort).to eq ["some", "skills", "one", "two", "three"].sort
    end
  end

  describe "ajax request" do
    let(:field_value_slot) { tags_element(find_field_value_element("user_id")) }
    let(:tags_input) { field_value_slot.find("span[contenteditable]") }
    let!(:zezel) { create :user, first_name: "Zezel", last_name: "Nunu" }
    let!(:users) { create_list :user, 15 }

    it "fetches the users" do
      expect(TestBuddy).to receive(:hi).with(zezel.id.to_s).at_least :once

      visit "/admin/resources/users/#{admin.slug}"
      open_panel_action(action_name: "Toggle inactive")

      tags_input.click
      tags_input.set("Zezel")
      wait_for_tags_to_load(field_value_slot)
      type(:down, :return)

      # TODO: fix "found unpermitted parameter: :user_id-dummy"
      # tags field passes a dummy param generated from a fake input which is always unpermitted
      with_temporary_class_option(ActionController::Parameters, :action_on_unpermitted_parameters, :log) do
        sleep 0.3
        click_on "Run"
      end
    end
  end

  describe "dropdown inside a top-layer action modal (AVO-1345)" do
    let(:field_value_slot) { tags_element(find_field_value_element("user_id")) }
    let(:tags_input) { field_value_slot.find("span[contenteditable]") }
    let!(:zezel) { create :user, first_name: "Zezel", last_name: "Nunu" }

    it "mounts the suggestions dropdown inside the modal popover, not behind it" do
      visit "/admin/resources/users/#{admin.slug}"
      # Scroll the page before opening the modal: Tagify positions in document
      # coordinates (input rect + page scroll), but the modal is a fixed popover,
      # so without correcting for the scroll offset the dropdown lands 200px off.
      page.execute_script("window.scrollTo(0, 200)")

      open_panel_action(action_name: "Toggle inactive")

      tags_input.click
      tags_input.set("Zezel")
      wait_for_tags_to_load(field_value_slot)

      expect(page).to have_selector(".tagify__dropdown")

      # The dropdown must be a descendant of the nearest top-layer ancestor
      # (the action modal popover), otherwise it paints under the modal.
      dropdown_in_top_layer = page.evaluate_script(<<~JS)
        !!document.querySelector('.tagify__dropdown')?.closest('[popover], dialog')
      JS

      expect(dropdown_in_top_layer).to be true

      # ...and it must be positioned against the input, not pushed 200px down by
      # the page scroll offset. A misplaced dropdown is what made it appear to
      # "close" when the cursor moved toward where it was drawn.
      expect(dropdown_gap_above_input).to be < 16

      # Tagify re-positions on document scroll / resize / autocomplete, each time
      # rewriting the dropdown's inline styles. The correction must survive those
      # repositions, otherwise the dropdown jumps out from under the cursor.
      page.execute_script("document.dispatchEvent(new Event('scroll'))")
      expect(dropdown_gap_above_input).to be < 16
    end

    # Vertical distance (px) between the input's bottom edge and the dropdown's
    # top edge, in viewport coordinates. ~0 when correctly anchored to the input.
    def dropdown_gap_above_input
      page.evaluate_script(<<~JS)
        (() => {
          const input = document.querySelector('[role="dialog"] tags.tagify')
          const dropdown = document.querySelector('.tagify__dropdown')
          const i = input.getBoundingClientRect()
          const d = dropdown.getBoundingClientRect()
          // place-below: dropdown top near input bottom; place-above: dropdown
          // bottom near input top. Return the smaller of the two gaps.
          return Math.min(Math.abs(d.top - i.bottom), Math.abs(d.bottom - i.top))
        })()
      JS
    end
  end

  describe "placeholder color (AVO-1272)" do
    let(:field_value_slot) { tags_element(find_field_value_element("user_id")) }

    it "uses the design-system token instead of tagify's hardcoded default" do
      visit "/admin/resources/users/#{admin.slug}"
      open_panel_action(action_name: "Toggle inactive")

      # Ensure the tagify element is in the DOM before reading computed styles.
      expect(field_value_slot).to have_selector("span[contenteditable]")

      tagify_default = "rgba(0, 0, 0, 0.4)"

      expected_color = page.evaluate_script(<<~JS)
        getComputedStyle(document.documentElement).getPropertyValue('--color-content-secondary').trim()
      JS

      placeholder_var = page.evaluate_script(<<~JS)
        getComputedStyle(document.querySelector('[role="dialog"] tags.tagify')).getPropertyValue('--placeholder-color').trim()
      JS

      pseudo_color = page.evaluate_script(<<~JS)
        getComputedStyle(document.querySelector('[role="dialog"] tags.tagify .tagify__input'), '::before').getPropertyValue('color').trim()
      JS

      expect(expected_color).not_to be_empty
      expect(placeholder_var).not_to eq(tagify_default)
      expect(pseudo_color).not_to eq(tagify_default)
      expect(placeholder_var).to eq(expected_color)
    end
  end

  describe "format_using with fetch_values_from" do
    let!(:users) { create_list :user, 2, first_name: "Bob" }
    let!(:courses) { create_list :course, 2, skills: users.pluck(:id) }
    let(:field_value_slot) { tags_element(find_field_value_element("skills")) }
    let(:tags_input) { field_value_slot.find("span[contenteditable]") }

    before do
      Avo::Resources::Course.with_temporary_items do
        field :name
        field :skills,
          as: :tags,
          fetch_values_from: "/admin/resources/users/get_users", # {value: 1, label: "Jose"}
          format_using: -> {
            User.find(value).map do |user|
              {
                value: user.id,
                label: user.name
              }
            end
          }
      end
    end

    after do
      Avo::Resources::Course.restore_items_from_backup
    end

    it "fetches the labels" do
      visit avo.resources_courses_path

      expect(page).to have_text "#{users[0].first_name} #{users[0].last_name}"
      expect(page).to have_text "#{users[1].first_name} #{users[1].last_name}"
    end

    it "keep correct tags on validations error and edit" do
      visit avo.new_resources_course_path

      tags_input.click
      tags_input.set("Bob")
      wait_for_tags_to_load(field_value_slot)
      type(:down)
      type(:down, :return)

      sleep 0.3
      save

      expect(page).to have_text "Name can't be blank"
      expect(page).to have_text "#{users[0].first_name} #{users[0].last_name}"

      fill_in "course_name", with: "The course"

      tags_input.click
      tags_input.set("Bob")
      wait_for_tags_to_load(field_value_slot)
      type(:down)
      type(:down, :return)

      sleep 0.3
      save

      expect(Course.last.skills.map(&:to_i)).to eql(users.pluck(:id))
    end
  end

  describe "fetch_values_from when typing during a search (#4103)" do
    let!(:user) { create :user, first_name: "Bob" }
    let!(:course) { create :course, skills: [] }
    let(:field_value_slot) { tags_element(find_field_value_element("skills")) }
    let(:tags_input) { field_value_slot.find("span[contenteditable]") }

    before do
      Avo::Resources::Course.with_temporary_items do
        field :name
        field :skills,
          as: :tags,
          enforce_suggestions: true,
          suggestions: [{value: "static", label: "Static suggestion"}],
          fetch_values_from: "/admin/resources/users/get_users",
          format_using: -> { [] }
      end
    end

    after do
      Avo::Resources::Course.restore_items_from_backup
    end

    it "stops loading when the search fails" do
      page.driver.browser.network.intercept(pattern: "*get_users*")
      page.driver.browser.on(:request) { |request| request.url.include?("get_users") ? request.abort : request.continue }

      visit avo.edit_resources_course_path(course)

      tags_input.click
      type("Bo")

      expect(page).to have_css(".tagify--loading")
      expect(page).to have_css(".tagify--loading", count: 0)
    end

    it "ignores the results of a search the user already typed past" do
      # Hold the "Bo" response in the browser until after the "Box" one has answered
      page.driver.browser.network.intercept(pattern: "*get_users*")
      page.driver.browser.on(:request) do |request|
        if request.url.end_with?("q=Bo")
          Thread.new do
            sleep 1
            request.continue
          end
        else
          request.continue
        end
      end

      visit avo.edit_resources_course_path(course)

      tags_input.click
      type("Bo")
      sleep 0.6 # past the 500ms debounce, so the "Bo" search is sent
      type("x")

      sleep 2.5 # let the "Box" search answer, then the held "Bo" one arrive after it

      expect(page).to have_css(".tagify--loading", count: 0)
      expect(tags_input).to have_text "Box"
      expect(page).not_to have_css(".tagify__dropdown__item")
    end
  end

  describe "fetch_values_from in select mode after a value is selected (#3317)" do
    let!(:bob) { create :user, first_name: "Bob", last_name: "Builder" }
    let!(:course) { create :course, skills: [] }
    let(:field_value_slot) { tags_element(find_field_value_element("skills")) }
    let(:tags_input) { field_value_slot.find("span[contenteditable]") }

    before do
      Avo::Resources::Course.with_temporary_items do
        field :name
        field :skills,
          as: :tags,
          mode: :select,
          enforce_suggestions: true,
          close_on_select: true,
          fetch_values_from: "/admin/resources/users/get_users",
          format_using: -> { [] }
      end
    end

    after do
      Avo::Resources::Course.restore_items_from_backup
    end

    it "fetches suggestions again when typing over the selected value" do
      searched_queries = []
      page.driver.browser.network.intercept(pattern: "*get_users*")
      page.driver.browser.on(:request) do |request|
        searched_queries << URI.decode_www_form(URI(request.url).query.to_s).to_h["q"]
        request.continue
      end

      visit avo.edit_resources_course_path(course)

      tags_input.click
      type("Bob")
      wait_until { searched_queries.include?("Bob") }
      wait_for_tags_to_load(field_value_slot)
      type(:down, :return)

      expect(field_value_slot).to have_css("tag", text: "Bob Builder")

      # Alice did not exist when "Bob" was fetched, so only a new fetch can list her.
      create :user, first_name: "Alice", last_name: "Smith"

      field_value_slot.find(".tagify__tag-text").click
      type(*Array.new("Bob Builder".length, :backspace), "Ali")

      wait_until { searched_queries.include?("Ali") }
      wait_for_tags_to_load(field_value_slot)

      expect(page).to have_css(".tagify__dropdown__item", text: "Alice Smith")
    end

    it "searches with pasted text, in the empty field and over the selected value" do
      searched_queries = []
      page.driver.browser.network.intercept(pattern: "*get_users*")
      page.driver.browser.on(:request) do |request|
        searched_queries << URI.decode_www_form(URI(request.url).query.to_s).to_h["q"]
        request.continue
      end

      visit avo.edit_resources_course_path(course)

      tags_input.click
      paste_into_focused_element("Bob")
      wait_until { searched_queries.include?("Bob") }
      wait_for_tags_to_load(field_value_slot)
      type(:down, :return)

      expect(field_value_slot).to have_css("tag", text: "Bob Builder")

      create :user, first_name: "Alice", last_name: "Smith"

      field_value_slot.find(".tagify__tag-text").click
      page.execute_script("document.execCommand('selectAll')")
      paste_into_focused_element("Ali")

      wait_until { searched_queries.include?("Ali") }
      wait_for_tags_to_load(field_value_slot)

      expect(page).to have_css(".tagify__dropdown__item", text: "Alice Smith")
    end

    it "deletes one character with Backspace after pasting over the selected value" do
      visit avo.edit_resources_course_path(course)

      tags_input.click
      type("Bob")
      wait_for_tags_to_load(field_value_slot)
      type(:down, :return)
      expect(field_value_slot).to have_css("tag", text: "Bob Builder")

      tag_text = field_value_slot.find(".tagify__tag-text")
      tag_text.click
      page.execute_script("document.execCommand('selectAll')")
      paste_into_focused_element("Ali")
      type(:backspace)

      expect(tag_text).to have_text(/\AAl\z/)
    end
  end

  describe "mode: :select" do
    let!(:projects) { create_list :project, 2 }

    it "on index" do
      Avo::Resources::Project.with_temporary_items do
        field :stage, as: :tags, mode: :select
        field :dummy_field, as: :tags,
          mode: :select,
          close_on_select: true,
          format_using: -> { [{value: "a_c2", label: "activity_category2"}] },
          suggestions: [
            {value: "a_c1", label: "activity_category1"},
            {value: "a_c2", label: "activity_category2"},
            {value: "a_c3", label: "activity_category3"}
          ]
      end

      visit avo.resources_projects_path

      expect(page).to have_text("activity_category2")
      expect(page).not_to have_text("a_c2")

      projects.each do |project|
        expect(page).to have_text(project.stage)
      end
    ensure
      Avo::Resources::Project.restore_items_from_backup
    end

    it "on show" do
      Avo::Resources::Project.with_temporary_items do
        field :stage, as: :tags, mode: :select
        field :dummy_field, as: :tags,
          mode: :select,
          close_on_select: true,
          format_using: -> { [{value: "a_c2", label: "activity_category2"}] },
          suggestions: [
            {value: "a_c1", label: "activity_category1"},
            {value: "a_c2", label: "activity_category2"},
            {value: "a_c3", label: "activity_category3"}
          ]
      end

      visit avo.resources_project_path(projects.first)

      expect(page).to have_text("activity_category2")
      expect(page).not_to have_text("a_c2")

      expect(page).to have_text(projects.first.stage)
    ensure
      Avo::Resources::Project.restore_items_from_backup
    end

    it "on edit / update" do
      expect(TestBuddy).to receive(:hi).with("dummy_field value is 'a_c2'").at_least :once

      Avo::Resources::Project.with_temporary_items do
        field :stage, as: :tags, mode: :select
        field :dummy_field, as: :tags,
          mode: :select,
          close_on_select: true,
          format_using: -> { [{value: "a_c2", label: "activity_category2"}] },
          suggestions: [
            {value: "a_c1", label: "activity_category1"},
            {value: "a_c2", label: "activity_category2"},
            {value: "a_c3", label: "activity_category3"}
          ]
      end

      visit avo.edit_resources_project_path(projects.first)

      sleep 1

      expect(page).not_to have_text("a_c2")
      expect(page).to have_text("activity_category2")

      expect(page).to have_text(projects.first.stage)

      click_on "Save"

      wait_for_path_to_be(path: avo.resources_project_path(projects.first))

      expect(page).to have_text(projects.first.stage)
    ensure
      Avo::Resources::Project.restore_items_from_backup
    end
  end
end

def wait_for_tags_to_load(element, time = Capybara.default_max_wait_time)
  klass = "tagify--loading"
  Timeout.timeout(time) do
    sleep(0.05) while element[:class].to_s.include?(klass)
  end
end

def paste_into_focused_element(text)
  page.execute_script(<<~JS, text)
    const clipboardData = new DataTransfer()
    clipboardData.setData("text/plain", arguments[0])
    document.activeElement.dispatchEvent(new ClipboardEvent("paste", {clipboardData, bubbles: true, cancelable: true}))
  JS
end

def tags_element(parent)
  parent.find "tags.tagify"
end

def wait_until
  Timeout.timeout(Capybara.default_max_wait_time) do
    loop until yield
  end
end
