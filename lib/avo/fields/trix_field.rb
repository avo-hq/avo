module Avo
  module Fields
    class TrixField < BaseField
      resizable_editor target: "trix-editor.trix-content"
      self.value_format = "HTML"

      attr_reader :always_show
      attr_reader :attachment_key
      attr_reader :hide_attachment_filename
      attr_reader :hide_attachment_filesize
      attr_reader :hide_attachment_url

      # Signed proof that a page drew an editor uploading to this record's attachment. It stands in for a field on the
      # Edit form at the attachments endpoint, since an editor a resource tool or an action draws has none.
      def self.upload_token(resource_name, record_param, attachment_key)
        upload_verifier.generate(attachment_key.to_s, purpose: "#{resource_name}/#{record_param}")
      end

      def self.valid_upload_token?(token, resource_name, record_param, attachment_key)
        upload_verifier.verified(token.to_s, purpose: "#{resource_name}/#{record_param}") == attachment_key.to_s
      end

      # Its own verifier, so a token naming an attachment never passes for a form param the save checks
      def self.upload_verifier
        Rails.application.message_verifier("avo/trix_uploads")
      end
      private_class_method :upload_verifier

      def initialize(id, **args, &block)
        super

        hide_on :index

        @always_show = args[:always_show] || false
        @attachment_key = args[:attachment_key]
        @attachments_disabled = args[:attachments_disabled]
        @hide_attachment_filename = args[:hide_attachment_filename] || false
        @hide_attachment_filesize = args[:hide_attachment_filesize] || false
        @hide_attachment_url = args[:hide_attachment_url] || false
      end

      # Identify if field is bonded to a rich text model attribute
      def is_action_text?
        return false if !defined?(ActionText::RichText) || record.nil? || !record.respond_to?(id)

        record.send(id).is_a?(ActionText::RichText)
      end

      def attachments_disabled
        # Return the value of attachments_disabled if explicitly provided
        return @attachments_disabled unless @attachments_disabled.nil?

        # By default enable attachments on action text
        return false if is_action_text?

        # Disable attachments if attachment_key is not present
        @attachment_key.blank?
      end

      def component_for_view(view)
        view = Avo::ViewInquirer.new(view)

        if view.edit? && (is_readonly? || is_disabled?)
          Avo::Fields::TrixField::ShowComponent
        else
          super
        end
      end
    end
  end
end
