require "rails_helper"

RSpec.describe ThirdPartyToolEntry, "statuses and submissions", :third_party_tools do
  let(:category) { create(:third_party_tool_category) }

  describe "status" do
    it "defaults to published for entries created by an admin" do
      expect(create(:third_party_tool_entry, category: category)).to be_published
    end

    it "only accepts known statuses" do
      entry = build(:third_party_tool_entry, category: category, status: "bogus")
      expect(entry).not_to be_valid
      expect(entry.errors[:status]).to be_present
    end
  end

  describe "ordering" do
    it "orders only published and hidden entries, leaving submissions out of the list" do
      a = create(:third_party_tool_entry, category: category, name: "A")
      create(:third_party_tool_entry, :pending, category: category, name: "P")
      b = create(:third_party_tool_entry, :hidden, category: category, name: "B")

      expect(category.listed_entries.map(&:name)).to eq(%w[A B])
      expect(category.published_entries.map(&:name)).to eq(%w[A])
      expect(b.move("up")).to be(true)
      expect(category.listed_entries.reload.map(&:name)).to eq(%w[B A])
      expect(a.reload.move("down")).to be(false)
    end

    it "puts an approved submission at the end of its category" do
      create(:third_party_tool_entry, category: category)
      create(:third_party_tool_entry, category: category)
      submission = create(:third_party_tool_entry, :pending, category: category)
      create(:third_party_tool_entry, category: category, name: "Added after the submission")

      submission.update!(status: "published")

      expect(category.listed_entries.reload.last).to eq(submission)
    end

    it "keeps a hidden entry's place when it is published again" do
      a = create(:third_party_tool_entry, category: category, name: "A")
      create(:third_party_tool_entry, category: category, name: "B")
      a.update!(status: "hidden")
      a.update!(status: "published")

      expect(category.listed_entries.reload.map(&:name)).to eq(%w[A B])
    end
  end

  describe "submission validations (context :submission)" do
    let(:attrs) do
      { category: category, name: "New Tool", url: "https://new-tool.example.com/", description: "is new.",
        submitter_discord: "new_user", status: "pending" }
    end

    it "accepts a complete submission" do
      expect(described_class.new(attrs)).to be_valid(:submission)
    end

    it "requires a description and a Discord username" do
      entry = described_class.new(attrs.merge(description: "", submitter_discord: ""))
      expect(entry).not_to be_valid(:submission)
      expect(entry.errors.attribute_names).to include(:description, :submitter_discord)
      expect(entry).to be_valid # an admin may leave both empty
    end

    it "strips a leading @ and surrounding spaces from the Discord username" do
      entry = described_class.new(attrs.merge(submitter_discord: "  @new_user "))
      entry.valid?(:submission)
      expect(entry.submitter_discord).to eq("new_user")
    end

    ["new_user", "a.b", "OldName#1234"].each do |name|
      it "accepts Discord username #{name.inspect}" do
        expect(described_class.new(attrs.merge(submitter_discord: name))).to be_valid(:submission)
      end
    end

    ["x", "has space", "<script>", "a" * 33, "name#12"].each do |name|
      it "rejects Discord username #{name.inspect}" do
        entry = described_class.new(attrs.merge(submitter_discord: name))
        expect(entry).not_to be_valid(:submission)
        expect(entry.errors[:submitter_discord]).to include("is not a valid Discord username")
      end
    end

    { published: [], hidden: [:hidden], pending: [:pending], rejected: [:rejected] }.each do |label, traits|
      it "refuses a URL that matches a #{label} entry" do
        create(:third_party_tool_entry, *traits, category: category, url: "https://www.New-Tool.example.com")
        entry = described_class.new(attrs)
        expect(entry).not_to be_valid(:submission)
        expect(entry.errors[:url]).to include("is already listed or has already been submitted")
      end
    end
  end

  describe "name" do
    it "must be a single line" do
      entry = build(:third_party_tool_entry, category: category, name: "Tool\nReview: https://evil.example")
      expect(entry).not_to be_valid
      expect(entry.errors[:name]).to include("must be a single line of text")
    end
  end

  describe ".normalize_url" do
    it "ignores scheme, www., case and a trailing slash" do
      expect(described_class.normalize_url("https://www.Example.com/Tools/")).to eq("example.com/Tools")
      expect(described_class.normalize_url("http://example.com/Tools")).to eq("example.com/Tools")
    end

    it "returns nil for non-http URLs" do
      expect(described_class.normalize_url("javascript:alert(1)")).to be_nil
      expect(described_class.normalize_url("not a url")).to be_nil
    end
  end
end
