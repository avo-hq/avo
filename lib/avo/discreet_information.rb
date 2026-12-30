require "prop_initializer"
require "action_view/helpers"

class Avo::DiscreetInformation
  extend PropInitializer::Properties
  include ActionView::Helpers::TagHelper
  include ActionView::Helpers::DateHelper

  prop :resource, reader: :public

  delegate :record, :view, to: :resource

  def items
    Array.wrap(resource.class.discreet_information).map do |item|
      if item == :timestamps
        timestamps_item
      elsif item == :created_at
        timestamp_item(key: :created_at)
      elsif item == :updated_at
        timestamp_item(key: :updated_at)
      elsif item == :id
        id_item
      else
        parse_payload(item)
      end
    end.flatten.compact
  end

  private

  def id_item
    {
      value: resource.record_param,
      key: "ID",
      as: :key_value
    }
  end

  def timestamps_item
    as = :icon
    return if record.created_at.blank? && record.updated_at.blank?

    time_format = "%Y-%m-%d %H:%M:%S"
    created_at = record.created_at.strftime(time_format)
    updated_at = record.updated_at.strftime(time_format)

    created_at_tag = if record.created_at.present?
      I18n.t("avo.created_at_timestamp", created_at:)
    end

    updated_at_tag = if record.updated_at.present?
      I18n.t("avo.updated_at_timestamp", updated_at:)
    end
    {
      title: tag.div(safe_join([created_at_tag, updated_at_tag].compact, tag.br), style: "text-align: right;"),
      icon: "tabler/outline/calendar-time",
      as:
    }
  end

  def timestamp_item(key:)
    return if record[key].blank?

    time_format = "%Y-%m-%d %H:%M:%S"
    timestamp = record[key].strftime(time_format)

    # Older versions of rails don't have the relative_time_in_words helper, and Rails ships its text only in English
    value = if defined?(relative_time_in_words) && I18n.exists?(:"datetime.relative.past")
      relative_time_in_words(record[key])
    else
      timestamp
    end

    {
      value:,
      key: I18n.t("avo.#{key}"),
      as: :key_value,
    }
  end

  def parse_payload(item)
    return unless item.is_a?(Hash)

    args = {
      record:,
      resource:,
      view:
    }

    visible = item[:visible].nil? || Avo::ExecutionContext.new(target: item[:visible], **args).handle

    return unless visible

    {
      title: Avo::ExecutionContext.new(target: item[:title], **args).handle,
      icon: Avo::ExecutionContext.new(target: item[:icon], **args).handle,
      url: Avo::Services::URIService.linkable(Avo::ExecutionContext.new(target: item[:url], **args).handle),
      target: Avo::ExecutionContext.new(target: item[:target], **args).handle,
      data: Avo::ExecutionContext.new(target: item[:data], **args).handle,
      text: Avo::ExecutionContext.new(target: item[:text], **args).handle,
      key: Avo::ExecutionContext.new(target: item[:key], **args).handle,
      value: Avo::ExecutionContext.new(target: item[:value], **args).handle,
      as: Avo::ExecutionContext.new(target: item[:as], **args).handle
    }
  end
end
