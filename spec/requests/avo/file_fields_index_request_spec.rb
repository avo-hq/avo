# frozen_string_literal: true

require "rails_helper"

RSpec.describe "File fields on the index", type: :request do
  let(:admin_user) { create :user, roles: {admin: true} }

  before do
    login_as admin_user, scope: :user
  end

  def storage_queries_for(path)
    queries = []
    callback = ->(*, payload) { queries << payload[:sql] if payload[:sql].include?('FROM "active_storage_') }
    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { get path }
    expect(response).to have_http_status :ok
    queries
  end

  it "loads the file and files fields of a table page in a fixed number of queries, whatever the number of rows" do
    3.times do |index|
      playground = Playground.create!(name: "Playground #{index}")
      playground.file_attachment.attach(io: StringIO.new("file"), filename: "file-#{index}.txt", content_type: "text/plain")
      playground.files_attachments.attach(Array.new(index + 1) { |n| {io: StringIO.new("files"), filename: "files-#{index}-#{n}.txt", content_type: "text/plain"} })
    end

    one_row = storage_queries_for "/admin/resources/playgrounds?view_type=table&per_page=1"
    three_rows = storage_queries_for "/admin/resources/playgrounds?view_type=table&per_page=3"

    expect(three_rows.size).to eq one_row.size
    expect(response.body).to include("file-0.txt", "file-1.txt", "file-2.txt", "1 file", "2 files", "3 files")
  end
end
