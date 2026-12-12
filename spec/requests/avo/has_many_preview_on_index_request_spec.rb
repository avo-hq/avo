# frozen_string_literal: true

require "rails_helper"

RSpec.describe "HasMany preview on index", type: :request do
  let(:admin_user) { create :user, roles: {admin: true} }
  let(:user) { create :user }
  # The association preview pages at the via_per_page default of 8.
  let!(:posts) { Array.new(9) { |index| create :post, user: user, name: "Previewable post #{index + 1}" } }
  let(:frame_id) { "has_many_field_preview_posts_#{user.to_param}" }

  before do
    login_as admin_user, scope: :user
  end

  context "with preview_on_index enabled" do
    around do |example|
      Avo::Resources::User.with_temporary_items do
        field :first_name, as: :text
        field :posts, as: :has_many, preview_on_index: true
      end

      example.run

      Avo::Resources::User.restore_items_from_backup
    end

    it "renders the count toggle and the collapsed preview row on the index" do
      get "/admin/resources/users"

      expect(response).to have_http_status :ok

      expect(response.body).to include %(data-controller="association-preview")
      expect(response.body).to include %(data-association-preview-frame-value="#{frame_id}")
      expect(response.body).to include %(data-association-preview-url-value=")
      expect(response.body).to include "association_preview"
      expect(response.body).to include %(id="#{frame_id}_row")
      expect(response.body).to include %(id="#{frame_id}")
    end

    it "renders only the records and pagination in the preview frame" do
      get "/admin/resources/users/#{user.to_param}/posts?turbo_frame=#{frame_id}&association_preview=true&view_type=table",
        headers: {"Turbo-Frame" => frame_id}

      expect(response).to have_http_status :ok
      expect(response.body).to include %(<turbo-frame id="#{frame_id}")
      expect(response.body).to include "Previewable post 9"
      expect(response.body).to include "Previewable post 2"
      expect(response.body).not_to include "Previewable post 1"

      # Pagination stays inside the preview.
      expect(response.body).to include "page=2"
      expect(response.body).to include "association_preview"

      # No search, filters, view toggle, or create/attach controls.
      expect(response.body).not_to include 'data-resource-search-target="input"'
      expect(response.body).not_to include "avo/filters_component"
      expect(response.body).not_to include "Create new post"
      expect(response.body).not_to include "Attach post"
    end

    it "keeps the preview rendering on the second page" do
      get "/admin/resources/users/#{user.to_param}/posts?turbo_frame=#{frame_id}&association_preview=true&view_type=table&page=2",
        headers: {"Turbo-Frame" => frame_id}

      expect(response).to have_http_status :ok
      expect(response.body).to include "Previewable post 1"
      expect(response.body).not_to include "Previewable post 9"
      expect(response.body).not_to include 'data-resource-search-target="input"'
      expect(response.body).not_to include "Create new post"
    end
  end

  context "without preview_on_index" do
    around do |example|
      Avo::Resources::User.with_temporary_items do
        field :first_name, as: :text
        field :posts, as: :has_many, show_on: :index
      end

      example.run

      Avo::Resources::User.restore_items_from_backup
    end

    it "renders the plain count without a toggle or preview row" do
      get "/admin/resources/users"

      expect(response).to have_http_status :ok
      expect(response.body).to include ">9</span>"
      expect(response.body).not_to include "association-preview"
      expect(response.body).not_to include %(id="#{frame_id}_row")
    end
  end
end
