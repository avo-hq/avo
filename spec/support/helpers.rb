def parsed_response
  JSON.parse(response.body)
end

def find_field_element(field_id)
  find("[data-field-id='#{field_id}']")
end

# The checkbox rendered by Avo::RowSelectorComponent. Matched on the leading actions so that adding
# an action to the component doesn't send every caller hunting for the new literal.
def record_selector_checkbox_selector
  'input[type="checkbox"][data-action^="input->item-selector#toggle"]'
end

# Only table rows get shift-select wired; grid items have no row to walk up to.
def shift_selectable_checkbox_selector
  'input[type="checkbox"][data-action*="record-selector#toggleMultiple"]'
end

def row_selector(index)
  %(tr[data-index="#{index}"])
end

def row_checkbox(index)
  find(%(#{record_selector_checkbox_selector}[data-index="#{index}"]))
end

# Turbo first shows its cached copy of a page it visits again, then swaps in the server's. Turbo marks <html>
# aria-busy until the visit is done, so wait for that, or the rows read can be the copy's and vanish mid-read.
def checked_row_indexes
  expect(page).to have_css("html:not([aria-busy]) #{record_selector_checkbox_selector}")
  all(record_selector_checkbox_selector).select(&:checked?).map { |checkbox| checkbox[:"data-index"].to_i }.sort
end

def field_wrapper(field_id, field_type = nil)
  if field_type.present?
    find("[data-field-id='#{field_id}'][data-field-type='#{field_type}']")
  else
    find("[data-field-id='#{field_id}']")
  end
end

def find_field_value_element(field_id)
  find("[data-field-id='#{field_id}'] [data-slot='value']")
end

def field_element_by_resource_id(field_id, resource_id = nil)
  if resource_id.present?
    find("[data-resource-id='#{resource_id}'] [data-field-id='#{field_id}']")
  else
    find("[data-field-id='#{field_id}']")
  end
end

def json_headers
  {"Content-Type" => "application/json"}
end

# Draws mount_avo into a fresh, isolated RouteSet so specs exercising route
# drawing (e.g. mount_lookbook config, plugin-engine mounting) never touch
# the dummy app's real routes.
def draw_mount_avo(**)
  routes = ActionDispatch::Routing::RouteSet.new
  routes.draw { mount_avo(**) }
  routes
end

class DummyRequest
  attr_accessor :ip
  attr_accessor :host
  attr_accessor :port

  def initialize(ip, host, port)
    @ip = ip
    @host = host
    @port = port
  end
end

def open_filters_menu
  find('[data-button="resource-filters"]').click
end

def toggle_filters_menu
  open_filters_menu
end

# A Tagify list slides open, and a click aimed at an option lands beside it until the slide ends.
def stop_the_slide
  page.execute_script("document.head.insertAdjacentHTML('beforeend', '<style>.tagify__dropdown__wrapper { transition: none !important; transform: none !important; max-height: 300px !important; }</style>')")
end

def pick(text)
  find(".tagify__dropdown__item", text: text).click
end

# Generators helpers
def check_files_and_clean_up(files = [], delete: true)
  files = Array.wrap files

  check_files_exist files
  delete_files(files) if delete
end

def check_files_exist(files = [])
  files.each do |paths|
    path = Rails.root.join(*paths)

    expect(File).to exist path.to_s
  end
end

def delete_files(files = [])
  files.each do |paths|
    path = Rails.root.join(*paths)
    File.delete(path.to_s) if File.exist?(path.to_s)
  end
end

def avo_home_path
  if Avo.configuration.home_path.respond_to? :call
    instance_exec(&Avo.configuration.home_path)
  else
    Avo.configuration.home_path
  end
end

def reload_page
  page.evaluate_script("window.location.reload()")
end

# Closes and reopens the browser window in system tests.
# That will reset any mocks/stubs/timezone setting you do at the code level.
def reset_browser
  Capybara.current_session.quit
end

# Gives a model an association the dummy app lacks, for one example.
def with_association(model, macro, name, scope = nil, **)
  reflections = model._reflections
  model.public_send(macro, name, scope, **)
  yield
ensure
  model._reflections = reflections
  model.clear_reflections_cache
end
