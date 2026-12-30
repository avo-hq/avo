require "rails_helper"

RSpec.describe "Listeners after navigation", type: :system do
  let(:project) { create :project }

  # Keeps the listeners that are on document and window from now on. The browser keeps them for the whole visit.
  def count_listeners
    page.execute_script <<~JS
      window.liveListeners = []
      const same = (a) => (b) => a.target === b.target && a.type === b.type && a.listener === b.listener && a.capture === b.capture
      const entry = (target, type, listener, options) => (
        { target, type, listener, capture: typeof options === "object" ? Boolean(options?.capture) : Boolean(options) }
      )
      for (const target of [document, window]) {
        const { addEventListener, removeEventListener } = target
        target.addEventListener = function (...args) {
          const added = entry(target, ...args)
          if (!args[2]?.once && !args[2]?.signal && !window.liveListeners.some(same(added))) window.liveListeners.push(added)
          return addEventListener.apply(this, args)
        }
        target.removeEventListener = function (...args) {
          const removed = same(entry(target, ...args))
          window.liveListeners = window.liveListeners.filter((live) => !removed(live))
          return removeEventListener.apply(this, args)
        }
      }
    JS
  end

  def live(type)
    page.evaluate_script("window.liveListeners.filter(({ type }) => type === '#{type}').length")
  end

  def turbo_visit(path)
    page.execute_script("Turbo.visit('#{path}')")
    expect(page).to have_current_path(path)
  end

  # The count after each of three visits to the page
  def counts(type, path, css)
    visit "/admin/resources/fish"
    count_listeners

    Array.new(3) do
      turbo_visit path
      expect(page).to have_css(css, visible: :all)
      turbo_visit "/admin/resources/fish"
      expect(page).to have_no_css(css, visible: :all)
      live(type)
    end
  end

  it "does not add up for a markdown editor" do
    expect(counts("keydown", "/admin/resources/projects/#{project.to_param}/edit", ".EasyMDEContainer").uniq.size).to eq 1
  end

  it "does not add up for a date filter" do
    expect(counts("resize", "/admin/resources/users", "[data-controller='date-time-filter'] .flatpickr-input").uniq.size).to eq 1
  end

  it "leaves one working editor after going back" do
    visit "/admin/resources/projects/#{project.to_param}/edit"
    expect(page).to have_css(".EasyMDEContainer", count: 1)
    turbo_visit "/admin/resources/fish"
    expect(page).to have_no_css(".EasyMDEContainer")
    page.go_back

    expect(page).to have_css(".EasyMDEContainer", count: 1)
    find(".CodeMirror").click
    page.driver.browser.keyboard.type("typed")
    expect(page).to have_css(".CodeMirror-line", text: "typed")
  end

  it "leaves one working date filter after going back" do
    visit "/admin/resources/users"
    inputs = page.all("[data-controller='date-time-filter'] input", visible: :all).size
    turbo_visit "/admin/resources/fish"
    page.go_back

    expect(page).to have_css("[data-controller='date-time-filter'] input", visible: :all, count: inputs)
    expect(page.evaluate_script("Boolean(document.querySelector(\"[data-controller='date-time-filter'] input\")._flatpickr)")).to be true
  end
end
