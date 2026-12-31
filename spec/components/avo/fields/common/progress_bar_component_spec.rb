require "rails_helper"

RSpec.describe Avo::Fields::Common::ProgressBarComponent, type: :component do
  it "closes the progress element so nothing after it becomes its content" do
    render_inline(described_class.new(value: 40))

    expect(rendered_content).to include("</progress>")
  end
end
