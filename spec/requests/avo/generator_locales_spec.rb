require "rails_helper"

RSpec.describe "Generator locale files" do
  it "translates the labels that were left in English" do
    expect(I18n.t("avo.nested.add_new_item", item: "x", locale: :uk)).not_to eq "Add new x"
    expect(I18n.t("avo.file", count: 2, locale: :nb)).not_to eq "files"
    expect(I18n.t("avo.file", count: 2, locale: :nn)).not_to eq "files"
    expect(I18n.t("avo.confirm", locale: :ro)).not_to eq "Confirm"
    expect(I18n.t("avo.file", count: 0, locale: :ar)).to be_present
  end

  # rails-i18n picks `few` for 2 and `many` for 5 here; without them it falls back to the wrong `other` form.
  it "has every plural form Russian and Polish need for N more items" do
    expect(I18n.t("avo.x_items_more", locale: :ru).keys).to include(:few, :many)
    expect(I18n.t("avo.x_items_more", locale: :pl).keys).to include(:few, :many)
  end
end
