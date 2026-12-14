require "rails_helper"

RSpec.describe "Appearance overrides", type: :request do
  let(:admin_user) { create :user, roles: {admin: true} }

  before { login_as admin_user }

  describe "color-scheme metadata" do
    {"light" => "light", "dark" => "dark", "auto" => "light dark"}.each do |scheme, content|
      it "advertises #{content} for a saved #{scheme} preference" do
        allow(Avo.configuration).to receive(:appearance).and_return(
          Avo::Configuration::Appearance.new(
            persistence: :database,
            load_settings: -> { {color_scheme: scheme} }
          )
        )

        get "/admin/failed_to_load"

        document = Nokogiri::HTML(response.body)
        expect(document.at_css('meta[name="color-scheme"]')["content"]).to eq(content)
      end
    end

    it "uses the locked scheme instead of the saved preference" do
      allow(Avo.configuration).to receive(:appearance).and_return(
        Avo::Configuration::Appearance.new(
          scheme: :light,
          lock: [:scheme],
          persistence: :database,
          load_settings: -> { {color_scheme: "dark"} }
        )
      )

      get "/admin/failed_to_load"

      document = Nokogiri::HTML(response.body)
      expect(document.at_css('meta[name="color-scheme"]')["content"]).to eq("light")
    end
  end

  context "when a configured value holds markup" do
    let(:markup) { "</style></script><script>alert(1)</script>" }

    it "keeps a color inside the style element and a theme name inside the script" do
      allow(Avo.configuration).to receive(:appearance).and_return(
        Avo::Configuration::Appearance.new(
          neutral_colors: Avo::Configuration::Appearance::NEUTRAL_SHADES.index_with { markup },
          neutrals: [markup],
          accents: [markup]
        )
      )

      get "/admin/failed_to_load"

      expect(response).to have_http_status(:ok)
      expect(Nokogiri::HTML(response.body).css("script").map(&:text)).not_to include("alert(1)")
    end
  end

  context "when neither neutral_colors nor accent_colors is configured" do
    before do
      allow(Avo.configuration.appearance).to receive(:brand_css_overrides).and_return(nil)
    end

    it "renders no brand-override style declarations" do
      get "/admin/failed_to_load"

      expect(response).to have_http_status(:ok)
      expect(response.body).not_to include("--color-avo-neutral-25:")
      expect(response.body).not_to include("--color-accent:")
    end
  end

  context "when overrides are configured" do
    let(:overrides_css) do
      <<~CSS
        @layer base {
          :root {
            --color-avo-neutral-25: oklch(0.99 0.01 240);
            --color-accent: oklch(0.6 0.2 260);
          }
        }
      CSS
    end

    before do
      allow(Avo.configuration.appearance).to receive(:brand_css_overrides).and_return(overrides_css)
    end

    it "emits the inline style tag with the override declarations" do
      get "/admin/failed_to_load"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("--color-avo-neutral-25: oklch(0.99 0.01 240);")
      expect(response.body).to include("--color-accent: oklch(0.6 0.2 260);")
      expect(response.body).to match(%r{<style\b[^>]*>.*--color-avo-neutral-25.*</style>}m)
    end

    it "preserves the favicon link tag emitted by the appearance partial" do
      get "/admin/failed_to_load"

      expect(response.body).to include('rel="icon"')
    end
  end
end
