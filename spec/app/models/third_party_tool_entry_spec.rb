require "rails_helper"

RSpec.describe ThirdPartyToolEntry, :third_party_tools do
  let(:category) { create(:third_party_tool_category) }

  describe "validations" do
    it "is valid with a name, an http(s) url and a category" do
      expect(build(:third_party_tool_entry, category: category)).to be_valid
      expect(build(:third_party_tool_entry, category: category, url: "http://example.com")).to be_valid
    end

    it "requires a name, url and category" do
      entry = described_class.new
      expect(entry).not_to be_valid
      expect(entry.errors.attribute_names).to include(:name, :url, :category)
    end

    it "allows a blank description" do
      expect(build(:third_party_tool_entry, category: category, description: nil)).to be_valid
    end

    ["javascript:alert(1)", "ftp://example.com/", "example.com", "https://", "not a url"].each do |url|
      it "rejects #{url.inspect}" do
        entry = build(:third_party_tool_entry, category: category, url: url)
        expect(entry).not_to be_valid
        expect(entry.errors[:url]).to be_present
      end
    end
  end

  describe "positions" do
    it "numbers entries separately within each category" do
      other = create(:third_party_tool_category)
      a1 = create(:third_party_tool_entry, category: category)
      b1 = create(:third_party_tool_entry, category: other)
      a2 = create(:third_party_tool_entry, category: category)

      expect([a1.position, a2.position, b1.position]).to eq([0, 1, 0])
      expect(category.entries.reload).to eq([a1, a2])
    end

    it "moves an entry to the end of its new category when the category changes" do
      other = create(:third_party_tool_category)
      existing = create(:third_party_tool_entry, category: other)
      moving = create(:third_party_tool_entry, category: category)

      moving.update!(category: other)

      expect(moving.position).to eq(existing.position + 1)
      expect(other.entries.reload).to eq([existing, moving])
    end
  end

  describe "#move" do
    it "reorders entries only within their own category" do
      other = create(:third_party_tool_category)
      a = create(:third_party_tool_entry, category: category, name: "A")
      b = create(:third_party_tool_entry, category: category, name: "B")
      x = create(:third_party_tool_entry, category: other, name: "X")

      expect(b.move("up")).to be(true)
      expect(category.entries.reload.map(&:name)).to eq(%w[B A])
      expect(x.reload.position).to eq(0)
      expect(a.move("down")).to be(false)
    end
  end
end
