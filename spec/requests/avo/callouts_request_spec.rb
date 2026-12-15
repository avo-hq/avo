require "rails_helper"

RSpec.describe "Resource callouts", type: :request do
  let(:admin_user) { create :user, roles: {admin: true} }
  let(:project) { create :project, name: "Review launch" }

  before { login_as admin_user }

  around do |example|
    declared = [Avo::Resources::Project, Avo::Resources::Comment, Avo::Resources::Attendee].index_with(&:callouts)
    example.run
  ensure
    declared.each { |resource, callouts| resource.callouts = callouts }
  end

  def callouts
    Nokogiri::HTML(response.body).css(".callouts > .callout")
  end

  it "renders nothing when the resource has no callouts" do
    Avo::Resources::Project.callouts = nil

    get "/admin/resources/projects"

    expect(response).to have_http_status(:ok)
    expect(Nokogiri::HTML(response.body).css(".callouts")).to be_empty
  end

  it "renders the callouts above the records on every view of the resource" do
    Avo::Resources::Project.callouts = [
      {type: :warning, title: "Heads up", body: "Projects sync every night."}
    ]

    ["", "/new", "/#{project.to_param}", "/#{project.to_param}/edit"].each do |path|
      get "/admin/resources/projects#{path}"

      expect(response).to have_http_status(:ok)
      expect(callouts.size).to eq(1)
      expect(callouts.first["class"]).to include("callout--warning")
      expect(callouts.first.at_css(".callout__title").text).to eq("Heads up")
      expect(callouts.first.at_css(".callout__body").text).to eq("Projects sync every night.")
      expect(Nokogiri::HTML(response.body).at_css("main .callouts, main .panel, main form")["class"]).to eq("callouts")
    end
  end

  it "evaluates blocks with the record, resource and view" do
    Avo::Resources::Project.callouts = [
      {
        type: -> { (record.name == "Review launch") ? :error : :info },
        title: -> { "#{resource.class} on #{view}" },
        body: -> { tag.strong(record.name) },
        icon: -> { "tabler/outline/flag" },
        url: -> { main_app.root_path(project: record.id) },
        target: -> { :_blank }
      },
      {body: -> { render Avo::DiscreetInformationComponent.new(text: record.name) }}
    ]

    get "/admin/resources/projects/#{project.to_param}"

    expect(callouts.last.at_css(".callout__body .discreet-information").text.strip).to eq("Review launch")

    callout = callouts.first
    expect(callout.name).to eq("a")
    expect(callout["class"]).to include("callout--error", "callout--link")
    expect(callout["href"]).to eq("/?project=#{project.id}")
    expect(callout["target"]).to eq("_blank")
    expect(callout.at_css(".callout__title").text).to eq("Avo::Resources::Project on show")
    expect(callout.at_css(".callout__body strong").text).to eq("Review launch")
  end

  it "links only to a path or to an http, https, mailto or tel url" do
    project.update!(name: "javascript:alert(1)")
    refused = ["javascript:alert(1)", " JavaScript:alert(1)", "java\tscript:alert(1)", "data:text/html,<script>alert(1)</script>"]
    linked = ["/billing?plan=pro:yearly", "https://example.com/billing", "mailto:billing@example.com"]
    Avo::Resources::Project.callouts = [
      {title: "From the record", url: -> { record.name }},
      *(refused + linked).map { |url| {title: "Website", url:} }
    ]

    get "/admin/resources/projects/#{project.to_param}"

    expect(callouts.size).to eq(8)
    expect(callouts.select { |callout| callout.name == "a" }.pluck("href")).to eq(linked)
  end

  it "escapes bodies that aren't marked as safe" do
    Avo::Resources::Project.callouts = [
      {title: "Unsafe", body: -> { "<script>alert('#{record.name}')</script>" }}
    ]

    get "/admin/resources/projects/#{project.to_param}"

    expect(callouts.first.at_css(".callout__body script")).to be_nil
    expect(callouts.first.at_css(".callout__body").text).to eq("<script>alert('Review launch')</script>")
  end

  it "shows only the callouts whose visible block allows the current view" do
    Avo::Resources::Project.callouts = [
      {title: "Everywhere"},
      {title: "Show only", visible: -> { view.show? }},
      {title: "Other project only", visible: -> { record&.name == "Other project" }}
    ]

    get "/admin/resources/projects"
    expect(callouts.map { |node| node.at_css(".callout__title").text }).to eq(["Everywhere"])

    get "/admin/resources/projects/#{project.to_param}"
    expect(callouts.map { |node| node.at_css(".callout__title").text }).to eq(["Everywhere", "Show only"])
  end

  it "keeps the form callouts when a create or an update fails" do
    Avo::Resources::Project.callouts = [
      {title: -> { "#{view}: #{record.errors[:name].join}" }, visible: -> { view.form? }}
    ]

    post "/admin/resources/projects", params: {project: {name: ""}}, as: :turbo_stream

    expect(callouts.first.text).to include("new: can't be blank")

    put "/admin/resources/projects/#{project.to_param}", params: {project: {name: ""}}, as: :turbo_stream

    expect(callouts.first.text).to include("edit: can't be blank")
  end

  it "renders a custom component with every resolved option" do
    stub_const("ProjectCalloutComponent", Class.new(Avo::CalloutComponent) do
      def call
        tag.div("#{@type}: #{@title} / #{@body} / #{@resource.record.name}", class: "callout project-callout")
      end
    end)
    Avo::Resources::Project.callouts = [
      {type: :success, title: "Done", body: -> { record.name }, component: "ProjectCalloutComponent"}
    ]

    get "/admin/resources/projects/#{project.to_param}"

    expect(callouts.first["class"]).to eq("callout project-callout")
    expect(callouts.first.text).to eq("success: Done / Review launch / Review launch")
  end

  it "hands a component that is not a callout the resolved options as keywords" do
    stub_const("PlainNoticeComponent", Class.new(ViewComponent::Base) do
      def initialize(title:, **options)
        @title = title
        @options = options
      end

      def call
        tag.div(@title, class: "plain-notice", data: {options: @options.keys.sort.join(" ")})
      end
    end)
    Avo::Resources::Project.callouts = [{title: "Plain", component: "PlainNoticeComponent"}]

    get "/admin/resources/projects"

    notice = Nokogiri::HTML(response.body).at_css(".callouts > .plain-notice")
    expect(notice.text).to eq("Plain")
    expect(notice["data-options"]).to eq("body icon resource target type url")
  end

  it "keeps the resource's callouts off association and array panels" do
    Avo::Resources::Comment.callouts = [{title: "Comment callout"}]
    Avo::Resources::Attendee.callouts = [{title: "Attendee callout"}]
    post_record = create :post
    course = create :course

    get "/admin/resources/posts/#{post_record.to_param}/comments?turbo_frame=has_many_field_show_comments"

    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include("Comment callout")

    get "/admin/resources/courses/#{course.to_param}/attendees?turbo_frame=has_many_field_show_attendees&view=show"

    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include("Attendee callout")

    get "/admin/resources/comments"

    expect(callouts.map(&:text).join).to include("Comment callout")
  end

  it "keeps the callouts out of a form opened in a modal" do
    Avo::Resources::Project.callouts = [{title: "Project callout"}]

    get "/admin/resources/projects/new", params: {via_belongs_to_resource_class: "Avo::Resources::User"}

    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include("Project callout")
  end

  it "raises on an unknown type" do
    Avo::Resources::Project.callouts = [{type: :danger, title: "Wrong"}]

    expect { get "/admin/resources/projects" }.to raise_error(ActionView::Template::Error, /Unknown callout type :danger.*info, success, warning, error/)
  end
end
