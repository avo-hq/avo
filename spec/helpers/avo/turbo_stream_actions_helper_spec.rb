require "rails_helper"

RSpec.describe Avo::TurboStreamActionsHelper, type: :helper do
  let(:turbo_stream) do
    Turbo::Streams::TagBuilder.new(self)
  end

  before do
    @view_context = helper
  end

  # Avo.boot prepends this into Turbo's TagBuilder, which never reloads. A reloadable copy would
  # be prepended again on every development reload, stacking stale copies in its ancestors.
  it "is not reloaded" do
    path = described_class.instance_method(:avo_download).source_location.first

    expect(Rails.autoloaders.main.dirs.find { |dir| path.start_with?("#{dir}/") }).to be_nil
  end

  describe "#avo_download" do
    subject do
      helper.avo_download(content:, filename:)
    end

    let(:content) { "file content" }
    let(:filename) { "file.txt" }

    it { is_expected.to have_css("turbo-stream[action=\"download\"]") }
    it { is_expected.to have_css("turbo-stream[content=\"file content\"]") }
    it { is_expected.to have_css("turbo-stream[filename=\"file.txt\"]") }
  end

  describe "#avo_flash_alerts" do
    subject do
      helper.avo_flash_alerts
    end

    before do
      allow(helper).to receive(:render).and_return("flash alerts")
      allow(helper).to receive(:flash).and_return(double(discard: {}))
    end

    it { is_expected.to have_css("turbo-stream[action=\"append\"]") }
    it { is_expected.to have_css("turbo-stream[target=\"alerts\"]") }
    it { is_expected.to include("<template>flash alerts</template>") }
  end

  describe "#avo_close_modal" do
    subject do
      helper.avo_close_modal
    end

    it { is_expected.to have_css("turbo-stream[action=\"replace\"]") }
    it { is_expected.to have_css("turbo-stream[target=\"#{Avo::MODAL_FRAME_ID}\"]") }
  end

  describe "#avo_update_belongs_to" do
    subject do
      helper.avo_update_belongs_to(
        relation_name: "user",
        target_name: "post[user_id]",
        frame_id: "modal_frame_nested",
        target_record_id: "42",
        target_resource_label: "Nested User",
        target_resource_class: "User"
      )
    end

    it { is_expected.to have_css('turbo-stream[action="update-belongs-to"][data-relation-name="user"]') }
    it { is_expected.to have_css('turbo-stream[data-target-name="post[user_id]"][data-target-record-id="42"]') }
    it { is_expected.to have_css('turbo-stream[data-frame-id="modal_frame_nested"]') }

    # The signature a copied `create_success_action` override calls: it still renders, unscoped.
    context "without a target name or frame" do
      subject do
        helper.avo_update_belongs_to(
          relation_name: "user",
          target_record_id: "42",
          target_resource_label: "Nested User",
          target_resource_class: "User"
        )
      end

      it { is_expected.to have_css('turbo-stream[action="update-belongs-to"][data-relation-name="user"]') }
      it { is_expected.not_to have_css("turbo-stream[data-target-name]") }
      it { is_expected.not_to have_css("turbo-stream[data-frame-id]") }
    end
  end

  # avo-hq/avo#5098
  describe "the turbo_power stream actions" do
    # Each turbo_power helper that Avo or a feature gem calls, with the arguments it passes.
    let(:calls) do
      {
        redirect_to: [["/admin/resources/posts"], {turbo_frame: "frame", status: 303}],
        turbo_frame_set_src: [["frame", "/admin/resources/posts"], {}],
        turbo_frame_reload: [["frame"], {}],
        add_css_class: [["body", "index-missing-resources"], {}],
        remove_css_class: [["body", "index-missing-resources"], {}],
        set_value: [["#entry_body", ""], {}]
      }
    end
    let(:builder) { Turbo::Streams::TagBuilder.new(helper) }

    def stream_attributes(html)
      Nokogiri::HTML.fragment(html).at_css("turbo-stream").to_h
    end

    it "writes turbo_power's tags even when the app redefines turbo_power's helpers" do
      expected = calls.to_h { |name, (args, kwargs)| [name, stream_attributes(builder.public_send(name, *args, **kwargs))] }
      calls.each_key do |name|
        Turbo::Streams::TagBuilder.define_method(name) { |*, **| %(<turbo-stream action="#{name}"></turbo-stream>) }
      end

      calls.each do |name, (args, kwargs)|
        expect(stream_attributes(builder.public_send(:"avo_#{name}", *args, **kwargs))).to eq(expected[name]), name.to_s
      end
    ensure
      calls.each_key { |name| Turbo::Streams::TagBuilder.remove_method(name) if Turbo::Streams::TagBuilder.method_defined?(name, false) }
    end
  end
end
