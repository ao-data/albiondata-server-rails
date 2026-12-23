# Posts a message about a new 3rd party tool submission to the Discord channel
# behind DISCORD_SUBMISSIONS_WEBHOOK_URL. Does nothing while that is blank.
#
# The review link comes from ADMIN_URL, never from the submitting request: a
# forged Host header must not be able to put its own link in the message.
class ThirdPartyToolSubmissionNotificationService
  DESCRIPTION_LIMIT = 300

  def self.call(entry_id)
    new(entry_id).call
  end

  def initialize(entry_id)
    @entry_id = entry_id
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
      review_line
    ].join("\n")
  end

  def review_line
    admin_url = ENV["ADMIN_URL"].to_s.strip
    admin_url.match?(%r{\Ahttps?://\S+\z}) ? "Review: #{admin_url}" : "Review it on the site's /admin page."
  end

  # Strips characters that would let submitted text change Discord formatting.
  def plain(text)
    text.to_s.gsub(/[*_~`|>\[\]()<]/, "")
  end
end
