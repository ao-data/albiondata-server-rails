require "rails_helper"

RSpec.describe "Admin review of 3rd party tool submissions", :admin, :third_party_tools, type: :request do
  let!(:category) { create(:third_party_tool_category, name: "Built on AODP") }

  it "refuses status changes when not signed in" do
    entry = create(:third_party_tool_entry, :pending, category: category)

    patch status_admin_third_party_tool_entry_path(entry, status: "published")

    expect(response).to redirect_to(admin_login_path)
    expect(entry.reload).to be_pending
  end

  describe "when signed in" do
    before { sign_in_admin }

    it "lists pending submissions with their submitter, and rejected ones separately" do
      create(:third_party_tool_entry, :pending, category: category, name: "Waiting Tool", submitter_discord: "waiting_user")
      create(:third_party_tool_entry, :rejected, category: category, name: "Declined Tool")
      create(:third_party_tool_entry, category: category, name: "Live Tool")

      get admin_root_path

      html = Nokogiri::HTML(response.body)
      expect(html.at_css("#pending").text).to include("Pending review (1)", "Waiting Tool", "waiting_user")
      expect(html.at_css("#pending").text).not_to include("Live Tool")
      expect(html.at_css("#rejected").text).to include("Rejected submissions (1)", "Declined Tool")
      expect(html.at_css("#entries").text).to include("Live Tool")
      expect(html.at_css("#entries").text).not_to include("Waiting Tool", "Declined Tool")
    end

    it "approves a submission, which then shows on the public page" do
      entry = create(:third_party_tool_entry, :pending, category: category, name: "Waiting Tool")

      patch status_admin_third_party_tool_entry_path(entry, status: "published")

      expect(response).to redirect_to(admin_root_path(anchor: "entries"))
      expect(entry.reload).to be_published
      expect(entry.reviewed_at).to be_present

      get third_party_tools_path
      expect(Nokogiri::HTML(response.body).css("ul.project-list li a").map(&:text)).to include("Waiting Tool")
    end

    it "rejects a submission" do
      entry = create(:third_party_tool_entry, :pending, category: category)

      patch status_admin_third_party_tool_entry_path(entry, status: "rejected")

      expect(response).to redirect_to(admin_root_path(anchor: "rejected"))
      expect(entry.reload).to be_rejected
      expect(entry.reviewed_at).to be_present
    end

    it "hides and re-publishes a listed entry" do
      entry = create(:third_party_tool_entry, category: category, name: "Live Tool")

      patch status_admin_third_party_tool_entry_path(entry, status: "hidden")
      expect(entry.reload).to be_hidden
      get third_party_tools_path
      expect(response.body).not_to include("Live Tool")

      patch status_admin_third_party_tool_entry_path(entry, status: "published")
      expect(entry.reload).to be_published
      get third_party_tools_path
      expect(response.body).to include("Live Tool")
    end

    it "never shows admin messages in the public form" do
      entry = create(:third_party_tool_entry, category: category, name: "Live Tool")

      patch status_admin_third_party_tool_entry_path(entry, status: "hidden")
      get third_party_tools_path

      expect(response.body).not_to include("is now hidden")
    end

    it "refuses an unknown status" do
      entry = create(:third_party_tool_entry, :pending, category: category)

      patch status_admin_third_party_tool_entry_path(entry, status: "bogus")

      follow_redirect!
      expect(response.body).to include("Unknown status.")
      expect(entry.reload).to be_pending
    end

    it "shows the submitter on the edit form" do
      entry = create(:third_party_tool_entry, :pending, category: category, submitter_discord: "waiting_user")

      get edit_admin_third_party_tool_entry_path(entry)

      expect(response.body).to include("waiting_user", "pending")
    end
  end
end
