require "rails_helper"

RSpec.describe "An action that raises", type: :system do
  let!(:course) { create :course, name: "Ruby" }

  def run_clear_name
    visit "/admin/resources/courses/#{course.id}"
    click_on "Actions"
    click_on "Clear name"
    click_on "Run"
  end

  # The dummy's test env raises errors into the spec. This gives the app production's or development's error pages.
  def with_error_pages(detailed:)
    env_config = Rails.application.env_config
    original = env_config.slice("action_dispatch.show_exceptions", "action_dispatch.show_detailed_exceptions")
    env_config["action_dispatch.show_exceptions"] = :all
    env_config["action_dispatch.show_detailed_exceptions"] = detailed
    yield
  ensure
    env_config.merge!(original)
  end

  it "shows a notification and reports the error when Rails shows no error details, as in production" do
    allow(Rails.error).to receive(:report).and_call_original

    with_error_pages(detailed: false) do
      run_clear_name

      expect(page).to have_text "Something went wrong while running the action."
    end
    expect(Rails.error).to have_received(:report).with(an_instance_of(ActiveRecord::RecordInvalid), handled: false)
  end

  it "shows the exception when Rails shows error details, as in development" do
    with_error_pages(detailed: true) do
      run_clear_name

      expect(page).to have_text "Validation failed: Name can't be blank"
    end
  end
end
