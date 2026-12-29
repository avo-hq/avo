require "rails_helper"
require "rails/generators"

RSpec.feature "resource generator", type: :feature, acquire_lock: :generator do
  it "generates the files" do
    files = [
      Rails.root.join("app", "avo", "resources", "kangaroo.rb").to_s,
      Rails.root.join("app", "controllers", "avo", "kangaroos_controller.rb").to_s
    ]

    Rails::Generators.invoke("avo:resource", ["kangaroo", "--quiet", "--skip"], {destination_root: Rails.root})

    check_files_and_clean_up files
  end

  context "when generating resources from a DB model" do
    it "generates with the correct date_time field type" do
      files = [
        Rails.root.join("app", "avo", "resources", "event.rb").to_s,
        Rails.root.join("app", "controllers", "avo", "events_controller.rb").to_s
      ]

      keeping_original_files(files) do
        Rails::Generators.invoke("avo:resource", ["event", "-q"], {destination_root: Rails.root})

        expect(File.read(files[0])).to include("field :event_time, as: :date_time")

        check_files_and_clean_up files
      end
    end
  end

  context "when the model has a budget column" do
    it "generates a field type that exists" do
      files = [
        Rails.root.join("app", "avo", "resources", "project.rb").to_s,
        Rails.root.join("app", "controllers", "avo", "projects_controller.rb").to_s
      ]

      keeping_original_files(files) do
        Rails::Generators.invoke("avo:resource", ["project", "-q"], {destination_root: Rails.root})

        expect(File.read(files[0])).to include("field :budget, as: :text")
        expect(File.read(files[0])).not_to include("as: :currency")

        check_files_and_clean_up files
      end
    end
  end

  context "when generating resources from a rich texts" do
    it "generates with the correct trix field type" do
      files = [
        Rails.root.join("app", "avo", "resources", "event.rb").to_s,
        Rails.root.join("app", "controllers", "avo", "events_controller.rb").to_s
      ]

      keeping_original_files(files) do
        Rails::Generators.invoke("avo:resource", ["event", "-q"], {destination_root: Rails.root})

        expect(File.read(files[0])).to include("field :body, as: :trix")

        check_files_and_clean_up files
      end
    end
  end

  context "when the model generator passes attribute types" do
    it "maps sized, attachment and rich text types to their fields" do
      files = [
        Rails.root.join("app", "avo", "resources", "gadget.rb"),
        Rails.root.join("app", "controllers", "avo", "gadgets_controller.rb")
      ]

      # `rails g model` hands its arguments over through this generator
      Rails::Generators.invoke(
        "rails:avo_resource",
        ["gadget", "price:decimal{10,2}", "label:string{40}", "cover_file:attachment", "scans:attachments", "story:rich_text", "-q", "-s"],
        {destination_root: Rails.root}
      )

      resource = files.first.read
      expect(resource).to include(
        "field :price, as: :number", "field :label, as: :text", "field :cover_file, as: :file",
        "field :scans, as: :files", "field :story, as: :trix"
      )
    ensure
      files.each { |file| FileUtils.rm_f(file) }
    end
  end

  context "when generating resources with polymorphic associations" do
    it "generates commented polymorphic fields" do
      files = [
        Rails.root.join("app", "avo", "resources", "review.rb").to_s,
        Rails.root.join("app", "controllers", "avo", "reviews_controller.rb").to_s
      ]

      keeping_original_files(files) do
        Rails::Generators.invoke("avo:resource", ["review", "-q", "-s"], {destination_root: Rails.root})

        # Types load in different order every time
        expect(File.read(files[0])).to include("field :reviewable, as: :belongs_to, polymorphic_as: :reviewable, types:")
        expect(File.read(files[0])).to include("Team")
        expect(File.read(files[0])).to include("Project")
        expect(File.read(files[0])).to include("Post")
        expect(File.read(files[0])).to include("Fish")

        check_files_and_clean_up files
      end
    end
  end
end

def keeping_original_files(files)
  # Add _temp to the end of the files name in order to keep the original ones
  files.each do |file_path|
    FileUtils.mv(file_path, "#{file_path}_temp")
  end

  begin
    yield
  ensure
    # Remove the _temp from the end of the files name in order to restore the original ones
    files.each do |file_path|
      FileUtils.mv("#{file_path}_temp", file_path)
    end
  end
end
