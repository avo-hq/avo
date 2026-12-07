# frozen_string_literal: true

module Avo
  module MediaLibrary
    # What the current user may do with a file, answered by the policies of the records the file is attached to.
    module Access
      extend self

      def scope(blobs)
        return blobs unless enforced?

        blobs.where.not(id: ActiveStorage::Attachment.select(:blob_id))
          .or(blobs.where(id: with_record_in_policy_scope(ActiveStorage::Attachment).select(:blob_id)))
      end

      # One record that hands the file over is enough, as it is on that record's own page. An unattached file is shared.
      def show?(blob)
        attachments = blob.attachments.to_a

        attachments.empty? || attachments.any? { |attachment| allows?(attachment, *read_actions(attachment)) }
      end

      # A new name shows on every record the file is attached to, so each of them has to allow an edit.
      def rename?(blob) = blob.attachments.all? { |attachment| allows?(attachment, :update) }

      # An embed is part of its record's content, so removing it asks what editing that record asks.
      def remove?(attachment) = allows?(attachment, embed?(attachment) ? :update : "delete_#{attachment.name}?")

      def allows?(attachment, *actions)
        # With no authorization client there is no policy to ask, here as everywhere else.
        return true unless enforced?

        # A rich text embed answers through the record the rich text belongs to.
        row = embed?(attachment) ? attachment.record : attachment
        resource_class = row && resource_for(row.record_type.safe_constantize)
        # Found through the policy scope, like on the record's own page. No resource or no record is a no.
        record = resource_class&.find_scope&.find_by(resource_class.model_class.primary_key => row.record_id)
        return false if record.nil?

        authorization = resource_class.new(record: record).authorization
        actions.all? { |action| authorization.authorize_action(action, record: record, raise_exception: false) }
      end

      private

      def enforced? = Avo.configuration.authorization_enabled?

      def embed?(attachment) = rich_text?(attachment.record_type)

      def rich_text?(type) = type == "ActionText::RichText"

      # The library hands out the file itself, so a file field's download rule applies. An embed has no such rule.
      def read_actions(attachment) = embed?(attachment) ? [:show] : [:show, "download_#{attachment.name}?"]

      def resource_for(model) = model && Avo.resource_manager.get_resource_by_model_class(model)

      # Takes the rows of a polymorphic table: attachments, or the rich texts that embeds are attached to.
      def with_record_in_policy_scope(rows)
        rows.distinct.pluck(:record_type).filter_map { |type|
          ids = ids_in_policy_scope(type)

          rows.where(record_type: type, record_id: comparable(ids, rows)) if ids
        }.reduce(rows.none, :or)
      end

      def ids_in_policy_scope(type)
        model = type.safe_constantize
        return if model.nil?
        return with_record_in_policy_scope(model).select(:id) if rich_text?(type)

        # A policy scope can be ordered and distinct, which Postgres refuses once only the key is selected.
        resource_for(model)&.find_scope&.reselect(model.primary_key)&.unscope(:order)
      end

      # A subquery can't compare a string record_id with a numeric key, so an app that mixes key types gets values.
      def comparable(ids, rows)
        key = ids.klass.primary_key

        (rows.type_for_attribute(:record_id).type == ids.klass.type_for_attribute(key).type) ? ids : ids.pluck(key)
      end
    end
  end
end
