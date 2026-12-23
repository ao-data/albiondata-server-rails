require "rails_helper"

RSpec.describe ThirdPartyToolSubmissionNotificationService, :third_party_tools do
  let(:category) { create(:third_party_tool_category, name: "Built on AODP") }
  let(:entry) do
    create(:third_party_tool_entry, :pending, category: category, name: "Spam **bold** @everyone",
                                              url: "https://tool.example.com/", description: "is a tool.\n@here line two",
                                              submitter_discord: "new_user")
  end

  around do |example|
    with_env("DISCORD_SUBMISSIONS_WEBHOOK_URL" => webhook, "ADMIN_URL" => "https://aodp.example/admin") { example.run }
  end

  context "when DISCORD_SUBMISSIONS_WEBHOOK_URL is set" do
    let(:webhook) { "https://discord.example/webhook" }

    it "posts the submission without allowing any mentions" do
      expect(HTTParty).to receive(:post) do |url, options|
        expect(url).to eq(webhook)
        body = JSON.parse(options[:body])
        expect(body["allowed_mentions"]).to eq("parse" => [])
        expect(body["content"]).to include("New 3rd party tool submission", "<https://tool.example.com/>",
                                           "Category: Built on AODP", "`new_user`", "Review: https://aodp.example/admin")
        expect(body["content"]).to include("Spam bold @everyone")
        expect(body["content"]).to include("> is a tool.\n> @here line two")
      end

      described_class.call(entry.id)
    end

    it "leaves out the link when ADMIN_URL is not set" do
      expect(HTTParty).to receive(:post) do |_url, options|
        content = JSON.parse(options[:body])["content"]
        expect(content).to include("Review it on the site's /admin page.")
        expect(content).not_to include("http://www.example.com")
      end

      with_env("ADMIN_URL" => "") { described_class.call(entry.id) }
    end

    it "does nothing once the entry has been reviewed or deleted" do
      expect(HTTParty).not_to receive(:post)
      entry.update!(status: "rejected")
      described_class.call(entry.id)
      described_class.call(0)
    end
  end

  context "when DISCORD_SUBMISSIONS_WEBHOOK_URL is blank" do
    let(:webhook) { "" }

    it "does nothing" do
      expect(HTTParty).not_to receive(:post)
      described_class.call(entry.id)
    end
  end
end
