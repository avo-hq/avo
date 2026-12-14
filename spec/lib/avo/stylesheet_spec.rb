require "rails_helper"

RSpec.describe "Avo's stylesheet" do
  # Such a rule makes the browser restyle the siblings of every element a page adds or moves, on every Avo page: a
  # card dragged on a large kanban board paid about 20 ms of style work per move (avo-hq/workspace#614).
  it "has no universal selector right after a sibling combinator" do
    css = Avo::Engine.root.join("app/assets/builds/avo/application.css").read.gsub(%r{/\*.*?\*/}m, "")

    expect(css.scan(/[^{};]*[+~]\s*\*[^{};]*\{/).map(&:strip)).to be_empty
  end
end
