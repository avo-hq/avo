# frozen_string_literal: true

require "rails_helper"

RSpec.feature Avo::SearchController, type: :controller do
  it "searches with the first 200 characters of the text" do
    create :course, name: "q" * 200

    get :show, params: {resource_name: "course", global: false, q: "#{"q" * 200}zzz"}

    expect(json["courses"]["count"]).to eq 1
  end
end
