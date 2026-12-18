# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Show page delete and detach confirmations", type: :request do
  let(:admin_user) { create :user, roles: {admin: true} }
  let!(:fish) { create :fish, user: admin_user }
  let(:delete_path) { "/resources/fish/" }
  let(:detach_path) { "/users/#{admin_user.to_param}/fish/" }

  before { login_as admin_user, scope: :user }

  # The user's has_one fish panel renders the fish's show controls, detach included.
  def confirmation_for(path, **params)
    get "/admin/resources/users/#{admin_user.to_param}/fish/#{fish.to_param}",
      params: {turbo_frame: "has_one_field_show_fish", **params},
      headers: {"Turbo-Frame" => "has_one_field_show_fish"}

    link = Nokogiri::HTML(response.body).css("a[data-turbo-method='delete']").find { |a| a["href"].include?(path) }
    link["data-turbo-confirm"]
  end

  it "uses the confirmation_message set on the delete and detach controls" do
    allow_any_instance_of(Avo::Resources::Fish).to receive(:render_show_controls).and_return([
      Avo::Resources::Controls::DeleteButton.new(confirmation_message: "Delete this fish for good?"),
      Avo::Resources::Controls::DetachButton.new(confirmation_message: "Let this fish go?")
    ])

    expect(confirmation_for(delete_path)).to eq "Delete this fish for good?"
    expect(confirmation_for(detach_path)).to eq "Let this fish go?"
  end

  it "asks to confirm a detach in the user's locale" do
    expect(confirmation_for(detach_path, force_locale: :fr))
      .to eq I18n.t("avo.are_you_sure_detach_item", item: "fish", locale: :fr)
  end
end
