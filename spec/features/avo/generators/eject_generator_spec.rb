require "rails_helper"
require "rails/generators"

RSpec.feature "eject generator", type: :feature do
  let(:components_path) { Rails.root.join("app", "components", "avo", "fields") }
  let(:partial_path) { Rails.root.join("app", "views", "avo", "partials", "_profile_menu_extra.html.erb") }

  before do
    # Stub the shell's yes? rather than the generator's, whose `def yes?(*args)` splat trips rspec-mocks' any_instance
    allow_any_instance_of(Thor::Shell::Basic).to receive(:yes?).and_return(true)
  end

  after do
    FileUtils.rm_rf(components_path.join("text_field"))
    FileUtils.rm_rf(components_path.join("ejected_scope"))
    FileUtils.rm_f(partial_path)
  end

  it "ejects nothing when the field components prompt is declined" do
    allow_any_instance_of(Thor::Shell::Basic).to receive(:yes?).and_return(false)

    Rails::Generators.invoke("avo:eject", ["--field-components", "text", "--skip-avo-version"], {destination_root: Rails.root})

    expect(components_path.join("text_field")).not_to exist
  end

  it "scopes only the ejected component's class when it is ejected by its name" do
    # The generator reads the files it ejected relative to the app's root
    Dir.chdir(Rails.root) do
      Rails::Generators.invoke(
        "avo:eject",
        ["--component", "Avo::Fields::TrixField::EditComponent", "--scope", "ejected_scope", "--skip-avo-version"],
        {destination_root: Rails.root}
      )
    end

    ejected = components_path.join("ejected_scope", "trix_field")
    expect(ejected.join("edit_component.rb").read).to include("class Avo::Fields::EjectedScope::TrixField::EditComponent", "Avo::Fields::TrixField.upload_token")
    expect(ejected.join("edit_component.html.erb").read).to be_present
  end

  it "leaves the version out when asked to, whatever other flags are passed" do
    expect {
      Rails::Generators.invoke("avo:eject", ["--partial", ":profile_menu_extra", "--skip-avo-version"], {destination_root: Rails.root})
    }.not_to output(a_string_including(Avo::VERSION)).to_stdout
  end
end
