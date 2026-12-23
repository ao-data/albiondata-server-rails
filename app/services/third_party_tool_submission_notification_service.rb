# Posts a message about a new 3rd party tool submission to the Discord channel
# behind DISCORD_SUBMISSIONS_WEBHOOK_URL. Does nothing while that is blank.
class ThirdPartyToolSubmissionNotificationService
  DESCRIPTION_LIMIT = 300

  def self.call(entry_id, admin_url)
    new(entry_id, admin_url).call
  end

  def initialize(entry_id, admin_url)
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

    HTTParty.post(url, body: payload(entry).to_json, headers: { "Content-Type" => "application/json" })
  end

  def payload(entry)
    {
      content: message(entry),
      # Submitted text must never ping anyone (@everyone, roles, users).
      allowed_mentions: { parse: [] }
    }
  end

  private

  def message(entry)
    [
      "📝 New 3rd party tool submission awaiting review",
      "**#{plain(entry.name)}** — <#{entry.url}>",
      "Category: #{plain(entry.category.name)}",
      "Submitted by Discord user: `#{entry.submitter_discord.to_s.delete('`')}`",
      "> #{plain(entry.description.to_s.truncate(DESCRIPTION_LIMIT)).gsub("\n", "\n> ")}",
      "Review: #{@admin_url}"
    ].join("\n")
  end

  # Strips characters that would let submitted text change Discord formatting.
  def plain(text)
    text.to_s.gsub(/[*_~`|>\[\]()<]/, "")
  end
end
