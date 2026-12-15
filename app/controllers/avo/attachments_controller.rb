module Avo
  class AttachmentsController < Avo::ApplicationController
    before_action :set_resource_name, only: [:destroy, :create]
    before_action :set_resource, only: [:destroy, :create]
    before_action :set_record, only: [:destroy, :create], if: -> { params[:id].present? }

    def create
      association_name = BaseResource.valid_attachment_name(@record, params[:attachment_key]) if @record.present?

      if association_name
        return render_upload_unauthorized if upload_refused?(association_name)
        return render_upload_unauthorized unless authorized_to_upload(association_name)

        blob = ActiveStorage::Blob.create_and_upload! io: params[:file].to_io, filename: params[:filename]
        @record.send(association_name).attach blob
      elsif params[:key].present?
        return render_upload_unauthorized unless authorized_to_trix_upload?

        blob = ActiveStorage::Blob.create_and_upload! io: params[:file].to_io, filename: params[:filename]
      else
        raise ActionController::BadRequest.new("Could not find the attachment association for #{params[:attachment_key]} (check the `attachment_key` for this Trix field)")
      end

      render json: {
        url: main_app.url_for(blob),
        href: main_app.url_for(blob),
        # Defined only when the app loads Action Text.
        sgid: blob.try(:attachable_sgid)
      }
    end

    def destroy
      if attachment_name.blank?
        flash[:error] = t("avo.failed_to_find_attachment")
      elsif delete_refused?(attachment_name) || !authorized_to(:delete)
        flash[:notice] = t("avo.not_authorized")
      else
        attachment = attachment_to_destroy

        if attachment.present?
          ActiveRecord::Base.transaction do
            @destroyed = attachment
            attachment.destroy!
            @record.reload
            unless @record.save
              @destroyed = nil
              raise ActiveRecord::Rollback
            end
          end

          if @destroyed.present?
            flash[:notice] = t("avo.attachment_destroyed")
          else
            flash[:error] = @record.errors.full_messages.join(", ")
          end
        else
          flash[:error] = t("avo.failed_to_find_attachment")
        end
      end

      respond_to do |format|
        format.turbo_stream do
          render "destroy"
        end
      end
    end

    private

    # The attachment association named in the URL, validated against the record
    # it is being requested on. Blank when the name is not an attachment on this
    # record, which keeps `params[:attachment_name]` out of the policy method
    # name below.
    def attachment_name
      return @attachment_name if defined?(@attachment_name)

      @attachment_name = BaseResource.valid_attachment_name(@record, params[:attachment_name])
    end

    # Resolve the attachment through the record and association that were
    # authorized. `params[:attachment_id]` is attacker-controlled and
    # independent of `params[:id]`, so an unscoped lookup here would let a user
    # authorized on one record destroy any attachment in the application.
    def attachment_to_destroy
      ActiveStorage::Attachment.find_by(
        id: params[:attachment_id],
        record: @record,
        name: attachment_name
      )
    end

    # An upload changes the record as its Edit form does, so it needs a field that form shows and leaves enabled, or
    # the proof an editor drawn elsewhere carries. The editors over the attachment decide first, then its file fields.
    def upload_refused?(name)
      return false if Avo::Fields::TrixField.valid_upload_token?(params[:upload_token], @resource_name, params[:id], name)

      fields = fields_shown_on(:edit)
      editors = fields.select { |field| field.try(:attachment_key).to_s == name }
      owners = editors.presence || fields.select { |field| file_field?(field) && field.attribute_id.to_s == name }

      owners.all?(&:is_disabled?)
    end

    # A delete comes from a file field's button on the Show page or the Edit form, drawn while the Edit form leaves
    # that field enabled. A field the Edit form disables keeps its files, even if the Show page declares it again.
    def delete_refused?(name)
      on_edit, on_show = [:edit, :show].map do |view|
        fields_shown_on(view).select { |field| file_field?(field) && field.attribute_id.to_s == name }
      end
      return true if on_edit.any? && on_edit.all?(&:is_disabled?)

      (on_show + on_edit).all? { |field| field.dup.hydrate(view: :edit).is_disabled? }
    end

    # Judged by the walker a save uses to tell which fields its form showed, so both agree on what a page hides
    def fields_shown_on(view)
      page = @resource.class.new(record: @record, view:, user: _current_user, params:).detect_fields
      hidden = page.fields_hidden_on_form

      page.get_field_definitions.select { |field| field.visible? && hidden.exclude?(field) }
    end

    def file_field?(field)
      field.is_a?(Avo::Fields::FileField) || field.is_a?(Avo::Fields::FilesField)
    end

    def authorized_to(action)
      @resource.authorization.authorize_action("#{action}_#{attachment_name}?", record: @record, raise_exception: false)
    end

    def authorized_to_upload(attachment_name)
      @resource.authorization.authorize_action("upload_#{attachment_name}?", record: @record, raise_exception: false)
    end

    # Without an id the upload comes from the New form, so it needs the same permission as creating the record.
    def authorized_to_trix_upload?
      action = @record.present? ? "update?" : "create?"

      @resource.authorization.authorize_action(action, record: @record || @resource.model_class, raise_exception: false)
    end

    def render_upload_unauthorized
      render json: {error: "Not authorized"}, status: :forbidden
    end
  end
end
