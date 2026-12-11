require "rails_helper"

RSpec.describe "Text field with as_html", type: :component do
  let(:record) { Project.new(name: %(<b>Apollo</b><img src="x" onerror="alert(1)">)) }

  {
    show: Avo::Fields::TextField::ShowComponent,
    index: Avo::Fields::TextField::IndexComponent
  }.each do |view, component|
    describe "on #{view}" do
      let(:resource) { Avo::Resources::Project.new(record:, view:) }

      def render_field(component, view, **args)
        field = Avo::Fields::TextField.new(:name, as_html: true, **args).hydrate(record:, resource:, view:)

        render_inline(component.new(field:, resource:))
      end

      it "sanitizes a plain string, so a handler stored in a record does not run" do
        render_field(component, view)

        expect(page).to have_css("b", text: "Apollo")
        expect(page).to have_css("img[src='x']")
        expect(page).not_to have_css("img[onerror]")
      end

      it "renders a safe string as it is" do
        render_field(component, view, format_using: -> { link_to "Docs", "https://example.com", target: "_blank" })

        expect(page).to have_css("a[href='https://example.com'][target='_blank']", text: "Docs")
      end
    end
  end
end
