require "rails_helper"

# `config.field_defaults` holds the options every field of a type starts with,
# keyed by the field type. A field's own options win over them.
RSpec.describe "Avo.configuration field defaults" do
  around do |example|
    original = Avo.configuration.field_defaults
    example.run
    Avo.configuration.field_defaults = original
  end

  def parse_field(args = {})
    Avo::Dsl::FieldParser.new(id: :name, **args).parse.instance
  end

  it "leaves fields of other types alone" do
    Avo.configuration.field_defaults = {text: {help: "Shown under every text field"}}

    expect(parse_field(as: :textarea).help).to be_nil
  end

  it "gives way to the field's own options, false and nil included" do
    Avo.configuration.field_defaults = {text: {help: "Shown under every text field", sortable: true, label_help: "Under the label"}}

    field = parse_field(as: :text, help: "Just this one", sortable: false, label_help: nil)

    expect(field).to have_attributes(help: "Just this one", sortable: false, label_help: nil)
  end

  it "applies the text defaults to fields declared without `as:`" do
    Avo.configuration.field_defaults = {text: {help: "Shown under every text field"}}

    expect(parse_field.help).to eq "Shown under every text field"
  end

  it "applies the defaults to fields declared with a class" do
    Avo.configuration.field_defaults = {text: {help: "Shown under every text field"}}

    expect(parse_field(as: Avo::Fields::TextField).help).to eq "Shown under every text field"
  end

  # marksmith registers one class as `:markdown` and `:marksmith`, and the class keeps the last name.
  it "applies the defaults of the name passed to `as:` when a field class is registered under a second name" do
    allow(Avo.field_manager).to receive(:all).and_return([{name: "nickname", class: Avo::Fields::TextField}])
    Avo.configuration.field_defaults = {nickname: {help: "Shown under every nickname field"}}

    expect(parse_field(as: :nickname).help).to eq "Shown under every nickname field"
  end

  it "builds a field from a frozen `nested:` default" do
    Avo.configuration.field_defaults = {has_many: {nested: {on: :forms}.freeze}}

    expect(parse_field(as: :has_many).nested).to eq(on: [:new, :edit])
  end

  it "accepts string keys" do
    Avo.configuration.field_defaults = {"text" => {"help" => "Shown under every text field"}}

    expect(parse_field(as: :text).help).to eq "Shown under every text field"
  end

  it "resets to no field defaults when set to nil" do
    Avo.configuration.field_defaults = {text: {help: "Shown under every text field"}}
    Avo.configuration.field_defaults = nil

    expect(Avo.configuration.field_defaults).to eq({})
  end

  it "raises when the value is not a hash" do
    expect { Avo.configuration.field_defaults = [:text] }
      .to raise_error(ArgumentError, /Must be a hash keyed by field type/)
  end

  it "raises when a field type's options are not a hash" do
    expect { Avo.configuration.field_defaults = {text: {sortable: true}, belongs_to: true} }
      .to raise_error(ArgumentError, /Invalid field defaults for \[:belongs_to\]/)
  end
end
