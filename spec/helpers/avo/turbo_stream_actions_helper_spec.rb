require "rails_helper"

RSpec.describe Avo::TurboStreamActionsHelper, type: :helper do
  let(:turbo_stream) do
    Turbo::Streams::TagBuilder.new(helper)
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
    def stream_attributes(html)
      Nokogiri::HTML.fragment(html).at_css("turbo-stream").to_h
    end

    {
      redirect_to: [["/admin/resources/posts"], {turbo_frame: "frame", status: 303}],
      turbo_frame_set_src: [["frame", "/admin/resources/posts"], {}],
      turbo_frame_reload: [["frame"], {}],
      add_css_class: [["body", "index-missing-resources"], {}],
      remove_css_class: [["body", "index-missing-resources"], {}],
      set_value: [["#entry_body", ""], {}]
    }.each do |name, (args, kwargs)|
      it "avo_#{name} writes turbo_power's tag even when the app redefines #{name}" do
        expected = stream_attributes(turbo_stream.public_send(name, *args, **kwargs))
        allow(turbo_stream).to receive(name).and_return("")

        expect(stream_attributes(turbo_stream.public_send(:"avo_#{name}", *args, **kwargs))).to eq expected
      end
    end
  end
end
