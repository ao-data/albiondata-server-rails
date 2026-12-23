# Posts a message about a new 3rd party tool submission to the Discord channel
# behind DISCORD_SUBMISSIONS_WEBHOOK_URL. Does nothing while that is blank.
#
# The review link is passed in by the controller, which only builds it while
# Rails checks Host headers, so a forged Host cannot put its own link here.
class ThirdPartyToolSubmissionNotificationService
  DESCRIPTION_LIMIT = 300

  # Raised for responses worth retrying (rate limited, Discord-side errors), so Sidekiq retries the job.
  class DeliveryError < StandardError; end

  def self.call(entry_id, admin_url = nil)
    new(entry_id, admin_url).call
  end

  def initialize(entry_id, admin_url = nil)
    @entry_id = entry_id
    @admin_url = admin_url
  end

  def call
    url = ENV["DISCORD_SUBMISSIONS_WEBHOOK_URL"]
    return if url.blank?

    entry = Multidb.use(ThirdPartyToolsDatabase::DATABASE) do
      ThirdPartyToolEntry.includes(:category).find_by(id: @entry_id)
    end
    return if entry.nil? || !entry.pending?

    response = HTTParty.post(url, body: payload(entry).to_json, headers: { "Content-Type" => "application/json" })
    return response if response.success?

    error = "[ThirdPartyToolSubmissionNotification] Discord webhook returned #{response.code} " \
            "for entry #{entry.id}: #{response.body.to_s.truncate(300)}"
    Rails.logger.error(error)
    Sidekiq.logger.error(error)
    raise DeliveryError, error if response.code == 429 || response.code >= 500

    response
  end

  def payload(entry)
    {
      content: message(entry),
      # Submitted text must never ping anyone (@everyone, roles, users).
      allowed_mentions: { parse: [] }
    }
  end

  private

  # Submitted text (name, description) is only ever placed inside inline code
  # or a code block, so it cannot add formatting, links or extra lines.
  def message(entry)
    [
      "📝 New 3rd party tool submission awaiting review",
      "Name: #{inline_code(entry.name)}",
      "URL: <#{entry.url}>",
      "Category: #{inline_code(entry.category.name)}",
      "Submitted by Discord user: #{inline_code(entry.submitter_discord)}",
      code_block(entry.description.to_s.truncate(DESCRIPTION_LIMIT)),
      review_line
    ].join("\n")
  end

  def review_line
    admin_url = @admin_url.to_s.strip
    admin_url.match?(%r{\Ahttps?://\S+\z}) ? "Review: #{admin_url}" : "Review it on the site's admin page."
  end

  def inline_code(text)
    single_line = text.to_s.gsub(/[[:cntrl:][:space:]]+/, " ").delete("`").strip
    "`#{single_line.presence || '-'}`"
  end

  def code_block(text)
    body = text.to_s.delete("`").gsub(/[^[:print:]\n]/, "").strip
    "```\n#{body.presence || '-'}\n```"
  end
end
