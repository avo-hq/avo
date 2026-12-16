require "rails_helper"

RSpec.describe "Actions", type: :system do
  let!(:user) { create :user }
  let!(:person) { create :person }

  describe "action visibility option" do
    context "index" do
      it "finds an action on index" do
        visit "/admin/resources/users"

        click_on "Actions"

        # Check to see if all the actions are present and which are disabled by default
        expect(page.find("a", text: "Toggle inactive")["data-disabled"]).to eq "true"
        expect(page.find("a", text: "Toggle admin")["data-disabled"]).to eq "true"
        expect(page.find("a", text: "Dummy action")["data-disabled"]).to eq "false"
        expect(page.find("a", text: "Download file")["data-disabled"]).to eq "false"
      end

      it "keeps disabled actions out of the keyboard tab order" do
        visit "/admin/resources/users"

        click_on "Actions"

        # Disabled actions must not be reachable via Tab and must announce their state.
        toggle_inactive = page.find("a", text: "Toggle inactive")
        expect(toggle_inactive["tabindex"]).to eq "-1"
        expect(toggle_inactive["aria-disabled"]).to eq "true"

        # Enabled actions stay in the natural tab order.
        dummy_action = page.find("a", text: "Dummy action")
        expect(dummy_action["tabindex"]).to be_nil
        expect(dummy_action["aria-disabled"]).to eq "false"
      end
    end

    context "has_many" do
      it "disables non-standalone actions until a record is selected" do
        team = create :team, team_members: [user]
        visit "/admin/resources/teams/#{team.id}"

        scroll_to team_members_frame = find('turbo-frame[id="has_many_field_show_team_members"]')

        within team_members_frame do
          click_on "Actions"

          expect(page.find("a", text: "Toggle inactive")["data-disabled"]).to eq "true"
          expect(page.find("a", text: "Dummy action")["data-disabled"]).to eq "false"

          check "Select item"
          click_on "Actions"

          expect(page.find("a", text: "Toggle inactive")["data-disabled"]).to eq "false"
        end
      end
    end

    context "show" do
      it "does not find an action on show" do
        visit "/admin/resources/users/#{user.id}"

        within all(".header__controls").first do
          click_on "Actions"
        end

        expect(page).not_to have_link "Dummy action"
        expect(page).to have_link "Toggle inactive"
        expect(page).to have_link "Toggle admin"
        expect(page).to have_link "Download file"
      end
    end

    context "edit" do
      it "finds the action on edit" do
        visit "/admin/resources/users/#{user.id}/edit"

        within ".header__controls" do
          click_on "Actions"
        end

        expect(page).to have_link "Toggle inactive"
        expect(page).to have_link "Toggle admin"
        expect(page).to have_link "Download file"
      end
    end

    context "new" do
      it "finds the action on show" do
        visit "/admin/resources/users/new"

        within ".header__controls" do
          click_on "Actions"
        end

        expect(page).not_to have_link "Toggle inactive"
        expect(page).not_to have_link "Download file"
        expect(page).to have_link "Toggle admin"
      end
    end
  end

  describe "action button should be hidden if no actions present" do
    context "index" do
      it "does not see the actions button" do
        visit "/admin/resources/people"

        expect(page).not_to have_button "Actions"
      end
    end

    context "show" do
      it "does not see the actions button" do
        visit "/admin/resources/people/#{person.id}"

        expect(page).not_to have_button "Actions"
      end
    end
  end

  describe "downloading files" do
    context "without File.open().read" do
      let(:content) { "On the fly dummy content." }
      let(:file_name) { "dummy-content.txt" }

      it "downloads the file and closes the modal" do
        visit "/admin/resources/users"

        click_on "Actions"
        click_on "Download file"
        click_on "Run"

        wait_for_download

        expect(downloaded?).to be true
        expect(download_content).to eq content
        expect(download.split("/").last).to eq file_name
      end
    end

    context "with File.open().read" do
      let(:content) { "Dummy content from the file.\n" }
      let(:file_name) { "dummy-file.txt" }

      it "downloads the file and closes the modal" do
        visit "/admin/resources/users"

        click_on "Actions"
        click_on "Download file"
        check "fields[read_from_file]"
        click_on "Run"

        wait_for_download

        expect(downloaded?).to be true
        expect(download_content).to eq content
        expect(download.split("/").last).to eq file_name
      end
    end

    context "with File.open().read on pdf" do
      let(:file_name) { "dummy-file.pdf" }

      it "downloads the file and closes the modal" do
        visit "/admin/resources/users"

        click_on "Actions"
        click_on "Download file"
        check "fields[read_from_pdf_file]"
        click_on "Run"

        wait_for_download

        # sleep 15

        expect(downloaded?).to be true
        expect(download_content).to eq File.read(Rails.root.join("db", "seed_files", file_name))
        expect(download.split("/").last).to eq file_name
      end
    end

    context "when the action also calls reload" do
      let(:content) { "On the fly dummy content." }
      let(:file_name) { "dummy-content.txt" }

      it "downloads the file and reloads the page" do
        visit "/admin/resources/users"

        expect(page).not_to have_text "Downloaded"

        click_on "Actions"
        click_on "Download file"
        check "fields[create_user_and_reload]"
        click_on "Run"

        wait_for_download

        expect(downloaded?).to be true
        expect(download_content).to eq content
        expect(download.split("/").last).to eq file_name

        # The record the action created shows up without a manual browser reload.
        expect(page).to have_text "Downloaded"
      end
    end
  end

  describe "default values" do
    it "displays the default value" do
      visit "/admin/resources/users/#{user.slug}/actions?action_id=Avo::Actions::ToggleInactive"

      expect(page).to have_field "fields[notify_user]", checked: true
      expect(page).to have_field "fields[message]", with: "Your account has been marked as inactive."
    end
  end

  describe "action authorization" do
    it "displays disabled action when not authorized" do
      visit "/admin/resources/users"
      click_on "Actions"
      expect(page.find("a", text: "Dummy action")["data-disabled"]).to eq "false"

      Avo::Actions::Sub::DummyAction.authorize = false
      visit "/admin/resources/users"
      click_on "Actions"
      expect(page).not_to have_link "Dummy action"

      visit "/admin/resources/users/actions?action_id=Avo::Actions::Sub::DummyAction"
      expect(page).to have_text "You are not authorized to perform this action."

      Avo::Actions::Sub::DummyAction.authorize = true
    end
  end

  describe "action close_modal_on_backdrop_click" do
    it "closes the modal on backdrop click" do
      Avo::Actions::ExportCsv.close_modal_on_backdrop_click = true

      visit "/admin/resources/projects"

      click_on "Actions"
      click_on "Export CSV"
      expect(page).to have_css(".modal:popover-open")
      page.driver.browser.mouse.click(x: 5, y: 5)

      expect(page).not_to have_selector '[data-controller="modal"]'
    end

    it "does not close the modal on backdrop click" do
      Avo::Actions::ExportCsv.close_modal_on_backdrop_click = false

      visit "/admin/resources/projects"

      click_on "Actions"
      click_on "Export CSV"
      expect(page).to have_css(".modal:popover-open")
      page.driver.browser.mouse.click(x: 5, y: 5)

      expect(page).to have_selector '[data-controller~="modal"]'

      click_on "Cancel"
      expect(page).not_to have_selector '[data-controller~="modal"]'
    end

    it "does not close the modal on Escape when backdrop closing is disabled" do
      Avo::Actions::ExportCsv.close_modal_on_backdrop_click = false

      visit "/admin/resources/projects"

      click_on "Actions"
      click_on "Export CSV"
      expect(page).to have_selector '[data-controller~="modal"]'

      find("body").native.send_keys(:escape)

      expect(page).to have_selector '[data-controller~="modal"]'
    end
  end

  # avo-hq/avo#4032
  describe "action hide_confirm_button" do
    around do |example|
      original = Avo::Actions::Test::DoNothing.hide_confirm_button
      Avo::Actions::Test::DoNothing.hide_confirm_button = true
      example.run
      Avo::Actions::Test::DoNothing.hide_confirm_button = original
    end

    it "does not run the action on Mod+Enter when the confirm button is hidden" do
      expect(TestBuddy).not_to receive(:hi)

      visit "/admin/resources/users"
      click_on "Actions"
      click_on "Do Nothing"
      expect(page).to have_selector "[role='dialog']"
      expect(page).not_to have_button "Run"

      # Focus the modal itself, as the submit hotkey listener sits on it rather than on the document.
      page.execute_script("document.querySelector('.modal:popover-open').focus()")
      page.driver.browser.keyboard.type([:meta, :enter])

      sleep 0.5
      expect(page).to have_selector "[role='dialog']"
      expect(page).not_to have_text "Nothing Done!!"
    end
  end

  describe "redirects when no confirmation" do
    it "redirects to hey page" do
      visit "/admin/resources/users"

      click_on "Actions"
      click_on "Test No Confirmation Redirect"

      expect(page).to have_text "hey en"
    end

    it "redirects to posts and don't redirect when navigating back" do
      visit avo.resources_users_path

      click_on "Actions"
      click_on "Redirect to Posts"

      wait_for_path_to_be(path: avo.resources_posts_path)

      page.go_back

      wait_for_path_to_be(path: avo.resources_users_path)
    end
  end

  describe "do_nothing" do
    it "closes the modal and flashes messages" do
      allow(TestBuddy).to receive(:hi).and_call_original
      expect(TestBuddy).to receive(:hi).with("Hello from Avo::Actions::Test::DoNothing handle method").at_least :once

      visit "/admin/resources/users/new"

      fill_in "user_first_name", with: "First name should persist after action."

      click_on "Actions"
      click_on "Do Nothing"
      expect(page).to have_css("turbo-frame#modal_frame")
      expect(page).to have_selector(modal = "[role='dialog']")
      click_on "Run"
      expect(page).not_to have_selector(modal)
      expect(page).to have_text "Nothing Done!!"
      expect(page).to have_field("user_first_name", with: "First name should persist after action.")
    end
  end

  describe "close_modal" do
    it "closes the modal and flashes messages" do
      allow(TestBuddy).to receive(:hi).and_call_original
      expect(TestBuddy).to receive(:hi).with("Hello from Avo::Actions::Test::CloseModal handle method").at_least :once

      visit "/admin/resources/users/new"

      fill_in "user_first_name", with: "First name should persist after action."

      expect(page).to have_title("Create new user — Avocadelicious")

      click_on "Actions"
      click_on "Close modal"
      expect(page).to have_css("turbo-frame#modal_frame")
      expect(page).to have_selector(modal = "[role='dialog']")
      click_on "Run"
      expect(page).not_to have_selector(modal)
      expect(page).to have_text "Modal closed!!"
      expect(page).to have_title("Cool title")
      expect(page).to have_field("user_first_name", with: "First name should persist after action.")
    end
  end

  describe "flexibility" do
    context "index" do
      it "finds same action on index with different name" do
        visit "/admin/resources/users"

        click_on "Actions"

        expect(page.find("a", text: "Dummy action")["data-disabled"]).to eq "false"

        visit "/admin/resources/cities"

        click_on "Actions"

        expect(page.find("a", text: "Dummy action city resource")["data-disabled"]).to eq "false"
      end
    end
  end

  # Double download action should keep page
  describe "turbo" do
    let!(:projects) { create_list :project, 4 }
    context "double action" do
      it "page persist" do
        visit "/admin/resources/projects"
        expect(page).to have_css('[data-component-name="avo/views/resource_index_component"]')

        check_select_all
        open_panel_action(action_name: "Export CSV")
        run_action
        expect(page).to have_css('[data-component-name="avo/views/resource_index_component"]')

        open_panel_action(action_name: "Export CSV")
        run_action
        expect(page).to have_css('[data-component-name="avo/views/resource_index_component"]')
      end
    end
  end

  describe "query" do
    let!(:users) { create_list :user, 6 }

    it "access query action show" do
      visit avo.resources_users_path(per_page: 3)

      open_panel_action(action_name: "Test query access ")

      expect(page).to have_text("message 0 selected")
      expect(page).to have_field("fields_selected", with: "0 selected def fields")
      expect(page).to have_text("cancel_button_label 0 selected")
      expect(page).to have_text("confirm_button_label 0 selected")
      expect(page).to have_text("Test query access 0")

      run_action

      expect(page).to have_text("succeed 0 selected")

      check_select_all
      open_panel_action(action_name: "Test query access ")

      expect(page).to have_text("message 3 selected")
      expect(page).to have_field("fields_selected", with: "3 selected def fields")
      expect(page).to have_text("cancel_button_label 3 selected")
      expect(page).to have_text("confirm_button_label 3 selected")
      expect(page).to have_text("Test query access 3")

      run_action

      expect(page).to have_text("succeed 3 selected")

      check_select_all
      click_on "Select all matching"

      open_panel_action(action_name: "Test query access ")

      user_count = User.count

      expect(page).to have_text("message #{user_count} selected")
      expect(page).to have_field("fields_selected", with: "#{user_count} selected def fields")
      expect(page).to have_text("cancel_button_label #{user_count} selected")
      expect(page).to have_text("confirm_button_label #{user_count} selected")
      expect(page).to have_text("Test query access #{user_count}")

      run_action

      expect(page).to have_text("succeed #{user_count} selected")
    end
  end

  describe "fields" do
    context "boolean group fields" do
      it "pass through fields params" do
        visit avo.resources_users_path

        open_panel_action(action_name: "Dummy action")
        check("fields_fun_switch_sure")

        run_action
        expect(page).to have_text "Sure, I love 🥑"
      end
    end
  end

  describe "fetch fields" do
    it "don't fetch when load index" do
      expect(TestBuddy).not_to receive(:hi).with("Dummy action fields")
      visit avo.resources_users_path
    end

    it "fetch when click on action" do
      expect(TestBuddy).to receive(:hi).with("Dummy action fields").at_least :once
      visit avo.resources_users_path
      open_panel_action(action_name: "Dummy action")
    end
  end

  describe "arguments" do
    it "access to arguments" do
      visit avo.resources_fish_index_path

      open_panel_action(action_name: "Dummy action")

      run_action

      expect(page).not_to have_text "Sure, I love 🥑"
      expect(page).to have_text "I love 🥑"
    end
  end

  describe "feedback notifications with timeout option" do
    it "shows persistent flash message when timeout is :forever" do
      visit avo.resources_fish_index_path

      open_panel_action(action_name: "Dummy action")

      run_action

      alert = find('div[data-controller="alert"]', text: "I love 🥑")
      expect(alert["data-alert-dismiss-after-value"]).to be_nil
    end

    it "overrides the default timeout when timeout is set" do
      visit avo.resources_fish_index_path

      open_panel_action(action_name: "Dummy action")

      run_action

      alert = find('div[data-controller="alert"]', text: "Warning response ✌️")
      expect(alert["data-alert-dismiss-after-value"]).to eq "10000"
    end
  end

  describe "callable labels" do
    it "pick label from arguments on run and cancel" do
      encoded_arguments = Avo::BaseAction.encode_arguments({
        cancel_button_label: "Cancel dummy action",
        confirm_button_label: "Confirm dummy action"
      })

      visit "#{avo.resources_users_path}/actions?action_id=Avo::Actions::Sub::DummyAction&arguments=#{encoded_arguments}"

      expect(page).to have_text "Cancel dummy action"
      expect(page).to have_text "Confirm dummy action"
    end
  end

  describe "select items on grid view" do
    let!(:post) { create :post }

    it "enables and disables the actions" do
      visit avo.resources_posts_path

      # Find disabled action
      click_on "Actions"
      expect(page.find("a", text: "Toggle post published")["data-disabled"]).to eq "true"

      # Hover grid element, select post, and verify that action is not disabled anymore
      find("[data-component-name=\"avo/index/grid_item_component\"][data-resource-name=\"posts\"][data-record-id=\"#{post.to_param}\"]").hover
      find(record_selector_checkbox_selector, visible: false).click
      click_on "Actions"
      expect(page.find("a", text: "Toggle post published")["data-disabled"]).to eq "false"

      # Hover grid element, "unselect" post, and verify that action is disabled again
      find("[data-component-name=\"avo/index/grid_item_component\"][data-resource-name=\"posts\"][data-record-id=\"#{post.to_param}\"]").hover
      find(record_selector_checkbox_selector, visible: false).click
      click_on "Actions"
      expect(page.find("a", text: "Toggle post published")["data-disabled"]).to eq "true"
    end

    # Regression for https://github.com/avo-hq/avo/pull/4595 — selected grid
    # records must reach the action (confirmation message + handle query).
    it "runs an action with the selected records on the products grid" do
      product = create :product, title: "Grid Product One"

      visit avo.resources_products_path

      grid_component = find(
        "[data-component-name=\"avo/index/grid_item_component\"]" \
        "[data-resource-name=\"products\"]" \
        "[data-record-id=\"#{product.to_param}\"]"
      )

      within grid_component do
        grid_component.hover
        find("input[type=checkbox]").click
      end

      open_panel_action(action_name: "Show products")

      expect(page).to have_text "Selected products: Grid Product One"

      run_action

      expect(page).to have_text "Selected products: Grid Product One"
    end
  end

  describe "record assignment" do
    let!(:fish) { create :fish, name: "the index test" }

    it "record is assigned when 1 selected from index view" do
      visit avo.resources_fish_index_path

      find("tr[data-resource-name=fish][data-record-id='#{fish.id}'] input[type=checkbox]").click

      open_panel_action(action_name: "Release fish")
      expect(page).to have_text "Are you sure you want to release the #{fish.name}?"
      select admin.name, from: "fields_user_id"

      run_action

      expect(page).to have_text "1 fish released with message '' by #{admin.name}."
    end
  end

  describe "reload records" do
    let!(:post) { create :post, published_at: nil }

    it "grid view" do
      visit avo.resources_posts_path

      grid_component = find("[id='avo/index/grid_item_component_#{post.to_param}']")

      within grid_component do
        expect(page).to have_text "Published: ❌"
        grid_component.hover
        find("input[type=checkbox]").click
      end

      open_panel_action(action_name: "Toggle post published")
      run_action

      within grid_component do
        expect(page).to have_text "Published: ✅"
      end
    end
  end

  #   let!(:roles) { { admin: false, manager: false, writer: false } }
  #   let!(:user) { create :user, active: true, roles: roles }

  #   context "index" do
  #     describe "without actions attached" do
  #       let(:url) { "/admin/resources/teams" }

  #       it "does not display the actions button" do
  #         visit url

  #         expect(page).not_to have_text "Actions"
  #       end
  #     end

  #     describe "with actions attached" do
  #       let!(:roles) { { admin: false, manager: false, writer: false } }
  #       let!(:second_user) { create :user, active: true, roles: roles }
  #       let(:url) { "/admin/resources/users" }

  #       it "displays the actions button disabled" do
  #         visit url

  #         expect(page).to have_button("Actions", disabled: true)
  #       end

  #       it "enables the button when selecting a record" do
  #         visit url

  #         expect(page).to have_button("Actions", disabled: true)

  #         find("tr[resource-name=users][resource-id="#{user.id}"] input[type=checkbox]").click

  #         expect(page).to have_button("Actions", disabled: false)
  #       end

  #       it "runs the action" do
  #         visit url

  #         expect(user.active).to be true
  #         expect(second_user.active).to be true

  #         find("tr[resource-name=users][resource-id="#{user.id}"] input[type=checkbox]").click
  #         find("tr[resource-name=users][resource-id="#{second_user.id}"] input[type=checkbox]").click

  #         expect(page).to have_button("Actions", disabled: false)

  #         click_on "Actions"
  #         click_on "Mark inactive"
  #         click_on "Run"

  #         wait_for_loaded

  #         expect(user.reload.active).to be false
  #         expect(second_user.reload.active).to be false
  #       end

  #       it "runs the action without confirmation" do
  #         visit url

  #         expect(user.roles["admin"]).to be false
  #         expect(second_user.roles["admin"]).to be false

  #         find("tr[resource-name=users][resource-id="#{user.id}"] input[type=checkbox]").click
  #         find("tr[resource-name=users][resource-id="#{second_user.id}"] input[type=checkbox]").click

  #         expect(page).to have_button("Actions", disabled: false)

  #         click_on "Actions"
  #         click_on "Make admin"

  #         wait_for_loaded

  #         # expect(page).to have_text "New admin(s) on the board!"
  #         expect(user.reload.roles["admin"]).to be true
  #         expect(second_user.reload.roles["admin"]).to be true
  #       end

  #       describe "when resources still selected" do
  #         it "runs the action" do
  #           visit url

  #           expect(page).to have_button("Actions", disabled: true)

  #           find("tr[resource-name=users][resource-id="#{user.id}"] input[type=checkbox]").click

  #           expect(page).to have_button("Actions", disabled: false)

  #           click_on "Posts"
  #           wait_for_loaded
  #           click_on "Users"
  #           wait_for_loaded

  #           expect(page).to have_button("Actions", disabled: true)
  #         end
  #       end
  #     end
  #   end

  #   context "show" do
  #     let!(:roles) { { admin: false, manager: false, writer: false } }
  #     let!(:user) { create :user, active: true, roles: roles }
  #     let!(:post) { create :post, published_at: nil }

  #     describe "with fields" do
  #       let(:url) { "/admin/resources/users/#{user.id}" }

  #       it "lists the action" do
  #         visit url

  #         click_on "Actions"

  #         expect(find(".js-actions-panel")).to have_text "Mark inactive"
  #       end

  #       it "opens the action modal and executes the action" do
  #         visit url
  #         expect(find_field_value_element("active")).to have_css "svg[data-checked="1"]"

  #         click_on "Actions"
  #         click_on "Mark inactive"

  #         expect(find(".vm--modal")).to have_text "Mark inactive"
  #         expect(find(".vm--modal")).to have_text "Notify user"
  #         expect(find(".vm--modal")).to have_text "Message"
  #         expect(find(".vm--modal #message").value).to eq "Your account has been marked as inactive."

  #         check "notify_user"
  #         fill_in "message", with: "Your account has been marked as very inactive."

  #         click_on "Run"
  #         wait_for_loaded

  #         expect(page).to have_text "Perfect!"
  #         expect(user.reload.active).to be false
  #         expect(find_field_value_element("active")).to have_css "svg[data-checked="0"]"
  #       end

  #       it "executes the action without confirmation" do
  #         visit url

  #         expect(find_field_value_element("roles").find("svg", match: :first)["data-checked"]).to eq "0"

  #         click_on "Actions"
  #         click_on "Make admin"

  #         sleep 0.2
  #         wait_for_loaded

  #         expect(user.reload.roles["admin"]).to be true
  #         expect(find_field_value_element("roles").find("svg", match: :first)["data-checked"]).to eq "1"
  #       end
  #     end

  #     describe "without fields" do
  #       let(:url) { "/admin/resources/posts/#{post.id}" }

  #       it "lists the action with a custom name" do
  #         visit url

  #         click_on "Actions"

  #         expect(find(".js-actions-panel")).to have_text "Toggle post published"
  #       end

  #       it "opens the action modal and executes the action" do
  #         visit url

  #         click_on "Actions"
  #         click_on "Toggle post published"

  #         expect(find(".vm--modal")).to have_text "Toggle post published"
  #         expect(find(".vm--modal")).to have_text "Are you sure, sure?"
  #         expect(find(".vm--modal")).to have_text "Toggle"
  #         expect(find(".vm--modal")).to have_text "Don"t toggle yet"

  #         click_on "Toggle"

  #         expect(page).to have_text "Perfect!"
  #         expect(post.reload.published_at).not_to be nil
  #         expect(current_path).to eq "/admin/resources/posts"
  #       end
  #     end
  #   end

  # The modal controller focuses the dialog when it connects, and Turbo focuses the [autofocus] input after
  # rendering the frame. Only a browser proves that order leaves the cursor in the field that asked for it.
  it "puts the cursor in the action field that sets autofocus" do
    create :review
    allow_any_instance_of(Avo::Actions::Test::ShowView).to receive(:fields) do |action|
      action.field :probe_text, as: :text
      action.field :probe_focus, as: :text, autofocus: true
    end

    visit "/admin/resources/reviews"
    open_panel_action(action_name: "Show view")

    expect(page).to have_css("input[name='fields[probe_focus]']:focus")
  end

  it "opens a date picker with a click and closes it on Escape before the modal" do
    create :review
    allow_any_instance_of(Avo::Actions::Test::ShowView).to receive(:fields) do |action|
      action.field :probe_date, as: :date
    end

    visit "/admin/resources/reviews"
    open_panel_action(action_name: "Show view")
    find("[data-field-id='probe_date'] input[type='text']").click
    expect(page).to have_css(".flatpickr-calendar.open")

    type :escape

    expect(page).to have_no_css(".flatpickr-calendar.open")
    expect(page).to have_css(".modal:popover-open")

    type :escape

    expect(page).to have_no_css(".modal:popover-open")
  end

  it "closes an allow-input picker's calendar on Escape before the modal, and lets an inline picker's Escape close it" do
    create :review
    allow_any_instance_of(Avo::Actions::Test::ShowView).to receive(:fields) do |action|
      action.field :probe_typed_date, as: :date, picker_options: {allowInput: true}
      action.field :probe_inline_date, as: :date, picker_options: {inline: true}
    end

    visit "/admin/resources/reviews"
    open_panel_action(action_name: "Show view")
    find("[data-field-id='probe_typed_date'] input[type='text']").click
    expect(page).to have_css(".flatpickr-calendar.open:not(.inline)")

    type :escape

    expect(page).to have_no_css(".flatpickr-calendar.open:not(.inline)")
    expect(page).to have_css(".modal:popover-open")

    find("[data-field-id='probe_inline_date'] input[type='text']").click
    type :escape

    expect(page).to have_no_css(".modal:popover-open")
  end

  # The picker's display input posted as `fake_probe_date`, outside `fields`, so the action's params called it
  # unpermitted (https://github.com/avo-hq/avo/discussions/2013). The suite raises on unpermitted params.
  it "sends a date field's value to the action and nothing from its picker" do
    create :review
    allow_any_instance_of(Avo::Actions::Test::ShowView).to receive(:fields) do |action|
      action.field :probe_date, as: :date, default: Date.new(2024, 2, 11)
    end
    allow_any_instance_of(Avo::Actions::Test::ShowView).to receive(:handle) do |action, fields:, **|
      action.succeed "probe_date=#{fields[:probe_date]}"
    end

    visit "/admin/resources/reviews"
    open_panel_action(action_name: "Show view")
    run_action

    expect(page).to have_text "probe_date=2024-02-11"
  end

  # An action's form has no record, so the editor has to take the field's value instead of reading it off one (AVO-2035).
  it "shows a markdown field's default and sends what was typed to the action" do
    create :review
    allow_any_instance_of(Avo::Actions::Test::ShowView).to receive(:fields) do |action|
      action.field :probe_markdown, as: :markdown, default: "Default notes"
    end
    allow_any_instance_of(Avo::Actions::Test::ShowView).to receive(:handle) do |action, fields:, **|
      action.succeed "probe_markdown=#{fields[:probe_markdown]}"
    end

    visit "/admin/resources/reviews"
    open_panel_action(action_name: "Show view")

    expect(page).to have_field("fields[probe_markdown]", with: "Default notes")

    fill_in "fields[probe_markdown]", with: "Typed notes"
    run_action

    expect(page).to have_text "probe_markdown=Typed notes"
  end

  # avo-hq/avo#2670
  describe "required fields" do
    before do
      create :review
      allow_any_instance_of(Avo::Actions::Test::ShowView).to receive(:fields) do |action|
        action.field :probe_text, as: :text, required: true
        action.field :probe_choice, as: :select, options: {"First" => "first", "Second" => "second"}, include_blank: true, required: -> { view.new? }
        action.field :probe_agree, as: :boolean, required: true
        action.field :probe_optional, as: :text
      end
    end

    it "keeps the modal open, and the action from running, until they're filled in" do
      visit "/admin/resources/reviews"
      open_panel_action(action_name: "Show view")

      within("[role='dialog']") { find("[data-target='submit_action']").click }

      expect(page).to have_selector "[role='dialog']"
      expect(page).to have_text "Probe text can't be blank"
      expect(page).to have_text "Probe choice can't be blank"
      expect(page).to have_text "Probe agree can't be blank"
      expect(page).not_to have_text "Probe optional can't be blank"
      expect(page).to have_css("input[name='fields[probe_text]'][aria-invalid='true']:focus")
      expect(page).not_to have_text "probe_hidden="

      # Each error goes away as soon as its field is filled in.
      fill_in "fields_probe_text", with: "Something"
      expect(page).not_to have_text "Probe text can't be blank"
      expect(page).to have_no_css("input[name='fields[probe_text]'][aria-invalid]")
      select "Second", from: "fields_probe_choice"
      expect(page).not_to have_text "Probe choice can't be blank"
      expect(page).to have_text "Probe agree can't be blank"

      check "fields_probe_agree"
      run_action

      expect(page).to have_text "view=index resource.view=index probe_hidden="
    end

    it "frames the empty editors with the error style the inputs get" do
      allow_any_instance_of(Avo::Actions::Test::ShowView).to receive(:fields) do |action|
        action.field :probe_text, as: :text, required: true
        action.field :probe_trix, as: :trix, required: true
        action.field :probe_tiptap, as: :tiptap, required: true
        action.field :probe_code, as: :code, required: true
        action.field :probe_easy_mde, as: :easy_mde, required: true
      end

      visit "/admin/resources/reviews"
      open_panel_action(action_name: "Show view")
      within("[role='dialog']") { find("[data-target='submit_action']").click }
      expect(page).to have_text "Probe easy mde can't be blank"

      frames = {
        input: "input[name='fields[probe_text]']",
        trix: "[data-field-id='probe_trix'] .card",
        tiptap: "[data-field-id='probe_tiptap'] .tiptap__field",
        code: "[data-field-id='probe_code'] .CodeMirror",
        easy_mde: "[data-field-id='probe_easy_mde'] .EasyMDEContainer"
      }
      shadows = frames.transform_values do |selector|
        page.evaluate_script("getComputedStyle(document.querySelector(#{selector.to_json})).boxShadow")
      end

      expect(shadows[:input]).not_to eq "none"
      expect(shadows).to eq frames.keys.index_with(shadows[:input])
    end

    it "reads the code and rich text editors as the user types" do
      allow_any_instance_of(Avo::Actions::Test::ShowView).to receive(:fields) do |action|
        action.field :probe_code, as: :code, required: true
        action.field :probe_tiptap, as: :tiptap, required: true
        action.field :probe_trix, as: :trix, required: true
        # Nobody can fill it in, so it must not hold back Run.
        action.field :probe_locked, as: :code, required: true, readonly: true
      end

      visit "/admin/resources/reviews"
      open_panel_action(action_name: "Show view")

      # Typed in and cleared again, the editor is still empty.
      find("[data-field-id='probe_tiptap'] .ProseMirror").click
      type "x", :backspace
      within("[role='dialog']") { find("[data-target='submit_action']").click }

      expect(page).to have_text "Probe code can't be blank"
      expect(page).to have_text "Probe tiptap can't be blank"
      expect(page).to have_text "Probe trix can't be blank"

      within("[data-field-id='probe_code'] .CodeMirror") do
        current_scope.click
        type "x = 1"
      end
      find("[data-field-id='probe_tiptap'] .ProseMirror").click
      type "T"
      find("[data-field-id='probe_trix'] trix-editor").click
      type "T"

      expect(page).not_to have_text "can't be blank"
      run_action

      expect(page).to have_text "view=index resource.view=index probe_hidden="
    end

    it "counts rich text holding only whitespace, and key_value rows without a key, as empty" do
      allow_any_instance_of(Avo::Actions::Test::ShowView).to receive(:fields) do |action|
        action.field :probe_key_value, as: :key_value, required: true
        action.field :probe_tiptap, as: :tiptap, required: true
        action.field :probe_trix, as: :trix, required: true
      end

      visit "/admin/resources/reviews"
      open_panel_action(action_name: "Show view")

      find("[data-field-id='probe_tiptap'] .ProseMirror").click
      type "   "
      find("[data-field-id='probe_trix'] trix-editor").click
      type "   "
      within("[role='dialog']") { find("[data-target='submit_action']").click }

      expect(page).to have_text "Probe tiptap can't be blank"
      expect(page).to have_text "Probe trix can't be blank"
      expect(page).to have_text "Probe key value can't be blank"
      expect(page).to have_css("[data-field-id='probe_key_value'] [data-button='add-row']:focus")

      find("[data-field-id='probe_key_value'] [data-button='add-row']").click
      find("[data-field-id='probe_key_value'] .key-value-input-value").fill_in with: "a value"
      expect(page).to have_text "Probe key value can't be blank"

      find("[data-field-id='probe_key_value'] .key-value-input-key").fill_in with: "a key"
      expect(page).not_to have_text "Probe key value can't be blank"
    end

    it "doesn't require a field because the model validates the attribute it's named after" do
      review = create :review
      allow_any_instance_of(Avo::Actions::Test::ShowView).to receive(:fields) do |action|
        action.field :body, as: :text
      end

      visit "/admin/resources/reviews/#{review.to_param}"
      open_panel_action(action_name: "Show view")
      fill_in "fields_body", with: ""
      run_action

      expect(page).to have_text "view=show resource.view=show probe_hidden="
    end

    context "without the confirmation modal" do
      around do |example|
        original = Avo::Actions::Test::ShowView.confirmation
        Avo::Actions::Test::ShowView.confirmation = false
        example.run
        Avo::Actions::Test::ShowView.confirmation = original
      end

      it "runs the action, as there's no form to fill in" do
        visit "/admin/resources/reviews"
        within(first(".header__controls")) { click_on "Actions" }
        click_on "Show view"

        expect(page).to have_text "view=index resource.view=index probe_hidden="
      end
    end
  end
end
