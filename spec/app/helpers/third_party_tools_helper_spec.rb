require "rails_helper"

RSpec.describe ThirdPartyToolsHelper, type: :helper do
  def entry(attrs)
    ThirdPartyToolEntry.new({ name: "Tool", url: "https://tool.example.com/" }.merge(attrs))
  end

  it "renders the link followed by the description" do
    html = helper.third_party_tool_entry_content(entry(description: "is a tool."))
    expect(html).to eq(%(<a target="_blank" rel="noopener" href="https://tool.example.com/">Tool</a> is a tool.))
  end

  it "attaches descriptions that start with punctuation directly to the link" do
    html = helper.third_party_tool_entry_content(entry(description: ": check prices."))
    expect(html).to end_with("Tool</a>: check prices.")
  end

  it "keeps the space before a description starting with a parenthesis" do
    html = helper.third_party_tool_entry_content(entry(description: "(forked from X) A bot."))
    expect(html).to end_with("Tool</a> (forked from X) A bot.")
  end

  it "renders only the link when there is no description" do
    html = helper.third_party_tool_entry_content(entry(description: nil))
    expect(html).to eq(%(<a target="_blank" rel="noopener" href="https://tool.example.com/">Tool</a>))
  end

  it "escapes HTML in the name and description" do
    html = helper.third_party_tool_entry_content(entry(name: "<b>T</b>", description: "is <script>x</script> & more"))
    expect(html).to include("&lt;b&gt;T&lt;/b&gt;")
    expect(html).to include("is &lt;script&gt;x&lt;/script&gt; &amp; more")
    expect(html).not_to include("<script>")
  end
end
