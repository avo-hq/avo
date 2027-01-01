# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Header control titles", type: :request do
  let(:admin_user) { create :user, roles: {admin: true} }
  let!(:fish) { create :fish, user: admin_user }

  before { login_as admin_user, scope: :user }

  def tooltip_of(selector)
    control = Nokogiri::HTML(response.body).at_css(selector)
    [control["title"], control["data-tippy"], control["aria-label"]]
  end

  it "shows the title set on the save, create, attach and detach buttons as their tooltip and accessible name", :aggregate_failures do
    allow_any_instance_of(Avo::Resources::Fish).to receive(:render_edit_controls) do |resource|
      [Avo::Resources::Controls::SaveButton.new(resource:, title: "Save this fish")]
    end
    allow_any_instance_of(Avo::Resources::Fish).to receive(:render_show_controls).and_return([
      Avo::Resources::Controls::DetachButton.new(title: "Detach this fish")
    ])
    allow_any_instance_of(Avo::Resources::Post).to receive(:render_index_controls).and_return([
      Avo::Resources::Controls::AttachButton.new(title: "Attach a post"),
      Avo::Resources::Controls::CreateButton.new(title: "Write a post")
    ])

    get "/admin/resources/fish/#{fish.to_param}/edit"
    expect(tooltip_of("button[type='submit'][data-hotkey='Mod+Enter']")).to eq ["Save this fish", "tooltip", "Save this fish"]

    get "/admin/resources/users/#{admin_user.to_param}/fish/#{fish.to_param}",
      params: {turbo_frame: "has_one_field_show_fish"},
      headers: {"Turbo-Frame" => "has_one_field_show_fish"}
    expect(tooltip_of("a[data-turbo-method='delete'][href*='/users/']")).to eq ["Detach this fish", "tooltip", "Detach this fish"]

    get "/admin/resources/users/#{admin_user.to_param}/posts",
      params: {turbo_frame: "has_many_field_show_posts"},
      headers: {"Turbo-Frame" => "has_many_field_show_posts"}
    expect(tooltip_of("a[data-target='attach']")).to eq ["Attach a post", "tooltip", "Attach a post"]
    expect(tooltip_of("a[data-target='create']")).to eq ["Write a post", "tooltip", "Write a post"]
  end

  it "shows the title set on the back, edit and delete buttons as their tooltip and accessible name", :aggregate_failures do
    allow_any_instance_of(Avo::Resources::Fish).to receive(:render_show_controls).and_return([
      Avo::Resources::Controls::BackButton.new(title: "Back to fish"),
      Avo::Resources::Controls::EditButton.new(title: "Edit this fish"),
      Avo::Resources::Controls::DeleteButton.new(title: "Delete this fish")
    ])

    get "/admin/resources/fish/#{fish.to_param}"
    expect(tooltip_of("a[data-go-back='true']")).to eq ["Back to fish", "tooltip", "Back to fish"]
    expect(tooltip_of("a[href*='/fish/#{fish.to_param}/edit']")).to eq ["Edit this fish", "tooltip", "Edit this fish"]
    expect(tooltip_of("a[data-control='destroy']")).to eq ["Delete this fish", "tooltip", "Delete this fish"]
  end
end
