module Avo
  module Fields
    class HasManyBaseField < ManyFrameBaseField
      attr_reader :attach_scope,
        :link_to_child_resource,
        :attach_fields,
        :attach_using,
        :preview_on_index

      def initialize(id, **args, &block)
        super

        @attach_scope = args[:attach_scope]
        # Defaults to nil so that if not set falls back to `link_to_child_resource` defined in the resource
        @link_to_child_resource = args[:link_to_child_resource]
        @attach_fields = args[:attach_fields]
        @attach_using = args[:attach_using] || args[:atach_using]
        @preview_on_index = args[:preview_on_index] || args[:expandable_on_index]

        show_on :index if preview_on_index?
      end

      # Opt-in index preview: the count on the index view toggles an expanded
      # table row below the record row, holding a Turbo Frame with the
      # association records (table view and pagination only).
      def preview_on_index?
        !!@preview_on_index
      end

      alias_method :expandable_on_index?, :preview_on_index?

      def preview_count
        association = @record&.public_send(association_name)

        association.respond_to?(:size) ? association.size : Array(association).size
      rescue
        0
      end

      # Unique per parent record, unlike the show-view frame, which is shared
      # by a single record's page: an index lists many records at once.
      def preview_turbo_frame
        record_param = @record&.to_param.to_s.gsub(/[^a-zA-Z0-9_-]/, "_")

        "#{self.class.name.demodulize.to_s.underscore}_preview_#{@id}_#{record_param}"
      end

      def preview_frame_url
        Avo::Services::URIService.parse(field_resource.record_path)
          .append_path(id.to_s)
          .append_query(preview_query_params)
          .to_s
      end

      # The association frame keeps the show panel's field lookup (scope,
      # attach fields, authorization) while asking the associations index
      # for the stripped-down preview rendering.
      def preview_query_params
        {
          view: :show,
          for_attribute: @for_attribute,
          turbo_frame: preview_turbo_frame,
          view_type: :table,
          association_preview: true
        }.compact
      end

      def attach_using_checkbox_list?
        @attach_using&.to_sym == :checkbox_list
      end
    end
  end
end
