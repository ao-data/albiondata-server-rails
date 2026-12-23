require "rails_helper"

RSpec.describe ThirdPartyToolCategory, :third_party_tools do
  describe "validations" do
    it "requires a name" do
      category = described_class.new(name: "")
      expect(category).not_to be_valid
      expect(category.errors[:name]).to include("can't be blank")
    end

    it "requires a unique name, ignoring case" do
      create(:third_party_tool_category, name: "Bots")
      category = described_class.new(name: "bots")
      expect(category).not_to be_valid
      expect(category.errors[:name]).to include("has already been taken")
    end
  end

  describe "positions" do
    it "appends new categories to the end" do
      a = create(:third_party_tool_category)
      b = create(:third_party_tool_category)
      c = create(:third_party_tool_category)

      expect([a, b, c].map(&:position)).to eq([0, 1, 2])
      expect(described_class.ordered).to eq([a, b, c])
    end
  end

  describe "#move" do
    let!(:a) { create(:third_party_tool_category, name: "A") }
    let!(:b) { create(:third_party_tool_category, name: "B") }
    let!(:c) { create(:third_party_tool_category, name: "C") }

    it "moves a category up" do
      expect(c.move("up")).to be(true)
      expect(described_class.ordered.map(&:name)).to eq(%w[A C B])
    end

    it "moves a category down" do
      expect(a.move("down")).to be(true)
      expect(described_class.ordered.map(&:name)).to eq(%w[B A C])
    end

    it "does nothing at either end of the list" do
      expect(a.move("up")).to be(false)
      expect(c.move("down")).to be(false)
      expect(described_class.ordered.map(&:name)).to eq(%w[A B C])
    end

    it "ignores unknown directions" do
      expect(b.move("sideways")).to be(false)
      expect(described_class.ordered.map(&:name)).to eq(%w[A B C])
    end

    it "renumbers positions when they have duplicates" do
      described_class.update_all(position: 0)
      expect(c.move("up")).to be(true)
      expect(described_class.ordered.pluck(:name, :position)).to eq([["A", 0], ["C", 1], ["B", 2]])
    end
  end

  describe "#destroy" do
    it "is refused while the category still has entries" do
      category = create(:third_party_tool_category)
      create(:third_party_tool_entry, category: category)

      expect(category.destroy).to be(false)
      expect(category.errors.full_messages.to_sentence).to match(/entries/i)
      expect(described_class.exists?(category.id)).to be(true)
    end

    it "deletes an empty category" do
      category = create(:third_party_tool_category)
      expect(category.destroy).to be_truthy
      expect(described_class.exists?(category.id)).to be(false)
    end
  end
end
