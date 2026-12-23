require "rails_helper"

RSpec.describe ThirdPartyToolSubmissionNotificationService, :third_party_tools do
  let(:category) { create(:third_party_tool_category, name: "Built on AODP") }
  let(:entry) do
    create(:third_party_tool_entry, :pending, category: category, name: "Spam **bold** @everyone `x`",
                                              url: "https://tool.example.com/", description: "is a tool.\n@here line two https://phish.example```",
                                              submitter_discord: "new_user")
  end

  let(:ok_response) { instance_double(HTTParty::Response, success?: true, code: 204, body: "") }

  around do |example|
    with_env("DISCORD_SUBMISSIONS_WEBHOOK_URL" => webhook) { example.run }
  end

  context "when DISCORD_SUBMISSIONS_WEBHOOK_URL is set" do
    let(:webhook) { "https://discord.example/webhook" }

    it "posts the submission without allowing any mentions" do
      expect(HTTParty).to receive(:post) do |url, options|
        expect(url).to eq(webhook)
        body = JSON.parse(options[:body])
        expect(body["allowed_mentions"]).to eq("parse" => [])
        expect(body["content"]).to eq(<<~MSG.chomp)
          📝 New 3rd party tool submission awaiting review
          Name: `Spam **bold** @everyone x`
          URL: <https://tool.example.com/>
          Category: `Built on AODP`
          Submitted by Discord user: `new_user`
          ```
          is a tool.
          @here line two https://phish.example
          ```
          Review: https://aodp.example/admin
        MSG
        ok_response
      end

      described_class.call(entry.id, "https://aodp.example/admin")
    end

    it "logs a rejected webhook call without retrying" do
      allow(HTTParty).to receive(:post).and_return(instance_double(HTTParty::Response, success?: false, code: 404, body: '{"message": "Unknown Webhook"}'))
      allow(Rails.logger).to receive(:error)

      expect { described_class.call(entry.id, "https://aodp.example/admin") }.not_to raise_error
      expect(Rails.logger).to have_received(:error).with(a_string_including("returned 404", "Unknown Webhook"))
    end

    it "raises so Sidekiq retries when Discord rate limits or fails" do
      allow(HTTParty).to receive(:post).and_return(instance_double(HTTParty::Response, success?: false, code: 429, body: "slow down"))

      expect { described_class.call(entry.id, "https://aodp.example/admin") }.to raise_error(described_class::DeliveryError, /returned 429/)
    end

    it "keeps a multi-line name on one line, so it cannot fake extra lines" do
      entry.update_column(:name, "Tool\nReview: https://evil.example/admin")

      expect(HTTParty).to receive(:post) do |_url, options|
        content = JSON.parse(options[:body])["content"]
        expect(content).to include("Name: `Tool Review: https://evil.example/admin`")
        expect(content.lines.grep(/\AReview:/)).to eq(["Review: https://aodp.example/admin"])
        ok_response
      end

      described_class.call(entry.id, "https://aodp.example/admin")
    end

    it "leaves out the link when no admin URL is given" do
      expect(HTTParty).to receive(:post) do |_url, options|
        content = JSON.parse(options[:body])["content"]
        expect(content).to include("Review it on the site's admin page.")
        expect(content).not_to include("http://www.example.com")
        ok_response
      end

      described_class.call(entry.id, nil)
    end

    it "does nothing once the entry has been reviewed or deleted" do
      expect(HTTParty).not_to receive(:post)
      entry.update!(status: "rejected")
      described_class.call(entry.id, "https://aodp.example/admin")
      described_class.call(0, "https://aodp.example/admin")
    end
  end

  context "when DISCORD_SUBMISSIONS_WEBHOOK_URL is blank" do
    let(:webhook) { "" }

    it "does nothing" do
      expect(HTTParty).not_to receive(:post)
      described_class.call(entry.id, "https://aodp.example/admin")
    end
  end
end
