# A local theme fixture: CSS, a partial override (_footer) and a brand asset,
# so request and system specs exercise every override kind through the
# app-side path (app/avo/themes + app/views/avo/themes/<id>). It leaves the
# neutral and scheme pickers open, so it is also the fixture for a theme that
# styles both schemes and lets the user's picks apply on top.
class Avo::Themes::Lagoon < Avo::BaseTheme
  self.title = "Lagoon"
  self.description = "Deep-water navbar, turquoise accent."
  self.lock = [:accent]
  self.appearance = {
    logo: "avo/themes/lagoon/logo.svg",
    # The navbar is deep teal in both schemes, so one light-on-dark mark serves both.
    logo_dark: "avo/themes/lagoon/logo.svg",
    chart_colors: %w[#0E7490 #2DD4BF #F59E0B]
  }
end
