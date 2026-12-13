module Avo
  # The themes core ships. Paper is Avo's stock look given a name and the one
  # theme that leaves the neutral, accent, and scheme pickers open; every other
  # built-in is a finished look drawn for one scheme. Where an editor palette
  # publishes both a light and a dark variant, each is its own theme, so the
  # picker says exactly what you get and no theme has to style a scheme it
  # was never designed for. Their stylesheets live together in
  # app/assets/stylesheets/avo/themes.css, which the layout links in the theme
  # slot, so `stylesheet` is nil on every one of them. Palette credits: NOTICE.
  #
  # They live under Avo::BuiltinThemes rather than Avo::Themes because the
  # latter is the host app's namespace (`app/avo/themes/`), and a core class
  # there would collide with a host theme of the same name.
  module BuiltinThemes
    class Base < Avo::BaseTheme
      abstract!
      self.stylesheet = nil

      class << self
        # Google Fonts `family=` values for the fonts this theme's block in themes.css names. The layout requests
        # them only for the themes a page can show, so an app that offers none of them never contacts Google.
        attr_writer :fonts

        def fonts = inherited_ivar(:@fonts) || []
      end

      def self.builtin? = true
    end

    class Paper < Base
      self.title = "Paper"
      self.description = "Avo's stock look. Pick your own neutral, accent, and scheme."
      self.lock = []
    end

    class Coastal < Base
      self.title = "Coastal"
      self.description = "Sand surfaces, a sand navbar, sea-glass accent."
      self.fonts = %w[Brygada+1918:wght@500..600 Public+Sans:wght@400..700]
    end

    class Redaction < Base
      self.title = "Redaction 50"
      self.description = "Ink on file paper framed by a black navbar and sidebar, Redaction 50 headings over Archivo."
      self.fonts = %w[Redaction+50 Archivo:wght@400..700]
    end

    class PlayfairDisplay < Base
      self.title = "Playfair Display"
      self.description = "Neutral surfaces with Playfair Display headings and descriptions."
      self.fonts = %w[Playfair+Display:wght@400..900 Schibsted+Grotesk:wght@400..700]
    end

    class Rose < Base
      self.title = "Rose"
      self.description = "Warm blush neutrals, deep rose navbar, rich rose accent."
      self.fonts = %w[Petrona:wght@500..700 Hanken+Grotesk:wght@400..700]
    end

    class Sunset < Base
      self.title = "Sunset"
      self.description = "Blush paper framed by a dusk-violet navbar and sidebar, magenta accent, amber warnings."
      self.fonts = %w[Besley:wght@400..700 Albert+Sans:wght@400..700]
    end

    class Avocado < Base
      self.title = "Avocado"
      self.description = "Buttery flesh surfaces wrapped in an avocado-skin navbar and sidebar, pit-brown ink."
      self.fonts = %w[Bricolage+Grotesque:opsz,wght@12..96,600..700 Nunito+Sans:wght@400..700]
    end

    class Midnight < Base
      self.title = "Midnight"
      self.description = "Cool near-black surfaces, electric indigo accent."
      self.scheme = :dark
      self.fonts = %w[Syne:wght@600..700 Host+Grotesk:wght@400..700]
    end

    class NeonShore < Base
      self.title = "Neon Shore"
      self.description = "Palm-night violet, flamingo-pink accent, sea-teal and sunset-orange signals."
      self.scheme = :dark
      self.fonts = %w[Unbounded:wght@500..700 Manrope:wght@400..700]
    end

    class Monokai < Base
      self.title = "Monokai"
      self.description = "Charcoal ground; pink, yellow, cyan, green accents."
      self.scheme = :dark
      self.attribution = "Monokai palette by Wimer Hazenberg (2006)."
      self.fonts = %w[Fira+Code:wght@500..700 Fira+Sans:wght@400;500;600;700]
    end

    class Dracula < Base
      self.title = "Dracula"
      self.description = "Purple-grey ground, purple and pink accents."
      self.scheme = :dark
      self.attribution = "Dracula theme by Zeno Rocha, MIT."
      self.fonts = %w[Sora:wght@600..700 Red+Hat+Text:wght@400..700]
    end

    class Nord < Base
      self.title = "Nord"
      self.description = "Arctic blue-grey ground, frost accents."
      self.scheme = :dark
      self.attribution = "Nord by Sven Greb, MIT."
      self.fonts = %w[JetBrains+Mono:wght@500..700 Onest:wght@400..700]
    end

    class SolarizedLight < Base
      self.title = "Solarized Light"
      self.description = "Cream base3 surfaces, a cream navbar, blue accent."
      self.attribution = "Solarized by Ethan Schoonover, MIT."
      self.fonts = %w[Spline+Sans+Mono:wght@500..600 Atkinson+Hyperlegible+Next:wght@400..700]
    end

    class SolarizedDark < Base
      self.title = "Solarized Dark"
      self.description = "Base03 surfaces, blue accent, the same sixteen colors."
      self.scheme = :dark
      self.attribution = "Solarized by Ethan Schoonover, MIT."
      self.fonts = %w[IBM+Plex+Mono:wght@500;600 IBM+Plex+Sans:wght@400;500;600;700]
    end

    class GruvboxLight < Base
      self.title = "Gruvbox Light"
      self.description = "Retro cream surfaces and a cream navbar, orange accent."
      self.attribution = "Gruvbox by Pavel Pertsev, MIT."
      self.fonts = %w[Chivo+Mono:wght@500..600 Chivo:wght@400..700]
    end

    class GruvboxDark < Base
      self.title = "Gruvbox Dark"
      self.description = "Retro warm browns, orange accent."
      self.scheme = :dark
      self.attribution = "Gruvbox by Pavel Pertsev, MIT."
      self.fonts = %w[Overpass+Mono:wght@500..700 Karla:wght@400..700]
    end

    class OneLight < Base
      self.title = "One Light"
      self.description = "Cool grey surfaces, blue accent."
      self.attribution = "One Dark / One Light by the Atom team, MIT."
      self.fonts = %w[Hubot+Sans:wght@500..700 Mona+Sans:wght@400..700]
    end

    class OneDark < Base
      self.title = "One Dark"
      self.description = "Blue-grey ground, blue and purple accents."
      self.scheme = :dark
      self.attribution = "One Dark / One Light by the Atom team, MIT."
      self.fonts = %w[Martian+Mono:wght@500..600 Golos+Text:wght@400..700]
    end

    class CatppuccinLatte < Base
      self.title = "Catppuccin Latte"
      self.description = "Pastel latte surfaces and a latte navbar, mauve accent."
      self.attribution = "Catppuccin by the Catppuccin organization, MIT."
      self.fonts = %w[Fredoka:wght@500..600 Rubik:wght@400..700]
    end

    class CatppuccinMocha < Base
      self.title = "Catppuccin Mocha"
      self.description = "Pastel mocha ground, mauve accent."
      self.scheme = :dark
      self.attribution = "Catppuccin by the Catppuccin organization, MIT."
      self.fonts = %w[Quicksand:wght@600..700 Mulish:wght@400..700]
    end

    class TokyoNightDay < Base
      self.title = "Tokyo Night Day"
      self.description = "Soft blue-grey day surfaces, blue accent."
      self.attribution = "Tokyo Night by Enrico Kaiser (enkia), MIT."
      self.fonts = %w[M+PLUS+1+Code:wght@500..600 M+PLUS+1:wght@400..700]
    end

    class TokyoNight < Base
      self.title = "Tokyo Night"
      self.description = "Deep navy, soft blue and cyan accents."
      self.scheme = :dark
      self.attribution = "Tokyo Night by Enrico Kaiser (enkia), MIT."
      self.fonts = %w[Chakra+Petch:wght@500;700 Wix+Madefor+Text:wght@400..700]
    end

    unless defined?(ALL)
      ALL = [
        Paper, Coastal, Rose, Sunset, Avocado, Midnight, NeonShore,
        Monokai, Dracula, Nord,
        SolarizedLight, SolarizedDark,
        GruvboxLight, GruvboxDark,
        OneLight, OneDark,
        CatppuccinLatte, CatppuccinMocha,
        TokyoNightDay, TokyoNight,
        Redaction, PlayfairDisplay
      ].freeze
    end

    def self.all = ALL

    def self.ids = ALL.map(&:id)

    # The editor palettes: every built-in that carries a license credit.
    def self.editor_themes = ALL.select(&:attribution)
  end
end
