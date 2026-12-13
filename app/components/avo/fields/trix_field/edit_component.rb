# frozen_string_literal: true

class Avo::Fields::TrixField::EditComponent < Avo::Fields::EditComponent
  attr_reader :resource

  def initialize(**args)
    @resource = args[:resource]
    @resource_id = args[:resource_id] || @resource&.record&.to_param
    @resource_name = args[:resource_name] || @resource&.singular_route_key

    super

    # A nested form (avo-nested) renders one editor per record of the same resource, so the form index
    # keeps their ids apart. The new-record template's index is NEW_RECORD, replaced on each clone.
    @input_id = if @resource_name.present?
      [@field.type, @resource_name, form&.index, @field.id].compact.join("_")
    elsif form.present?
      "#{@field.type}_#{form.index}_#{@field.id}"
    end
  end

  # The controller element should have a unique_selector attribute.
  # It's used to identify the specific editor for the media library to delegate the attach event to.
  def data
    values = {
      resource_name: @resource_name,
      resource_id: @resource_id,
      unique_selector: ".#{@input_id}", # mandatory
      attachments_disabled: @field.attachments_disabled,
      attachment_key: @field.attachment_key,
      upload_token: upload_token,
      hide_attachment_filename: @field.hide_attachment_filename,
      hide_attachment_filesize: @field.hide_attachment_filesize,
      hide_attachment_url: @field.hide_attachment_url,
      is_action_text: @field.is_action_text?,
      upload_warning: t("avo.you_cant_upload_new_resource"),
      attachment_disable_warning: t("avo.this_field_has_attachments_disabled")
    }.transform_keys { |key| "trix_field_#{key}_value" }

    {
      controller: "trix-field",
      trix_field_target: "controller",
      action: "insert-attachment->trix-field#insertAttachment",
      **values,
    }
  end

  private

  def upload_token
    return if @field.attachments_disabled

    Avo::Fields::TrixField.upload_token(@resource_name, @resource_id, @field.attachment_key)
  end
end
