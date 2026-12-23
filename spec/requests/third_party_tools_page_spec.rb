require "rails_helper"

RSpec.describe "GET /3rd-party-tools", :third_party_tools, type: :request do
  it "renders a section per category, in order, with its entries in order" do
    built_on = create(:third_party_tool_category, name: "Sites and tools built on AODP")
    unrelated = create(:third_party_tool_category, name: "Sites / Projects not related to AODP")

    create(:third_party_tool_entry, category: built_on, name: "Albion Free Market", url: "https://albionfreemarket.com/",
                                    description: "is a platform where you can assess market prices.")
    create(:third_party_tool_entry, category: built_on, name: "AO MCT", url: "https://aomct.app/",
                                    description: ": check how much silver went into a weapon.")
    create(:third_party_tool_entry, category: unrelated, name: "DPS tracker", url: "https://github.com/x/y", description: nil)

    get third_party_tools_path

    expect(response).to have_http_status(:ok)
    html = Nokogiri::HTML(response.body)
    sections = html.css("main section.content-section").select { |s| s.at_css("ul.project-list") }

    expect(sections.map { |s| s.at_css("h2").text }).to eq(["Sites and tools built on AODP", "Sites / Projects not related to AODP"])

    first_items = sections.first.css("ul.project-list > li")
    expect(first_items.map(&:text)).to eq([
      "Albion Free Market is a platform where you can assess market prices.",
      "AO MCT: check how much silver went into a weapon."
    ])
    link = first_items.first.at_css("a")
    expect(link["href"]).to eq("https://albionfreemarket.com/")
    expect(link["target"]).to eq("_blank")
    expect(link["rel"]).to eq("noopener")

    expect(sections.last.css("ul.project-list > li").map(&:text)).to eq(["DPS tracker"])
  end

  it "follows the order set in the admin" do
    first = create(:third_party_tool_category, name: "First")
    second = create(:third_party_tool_category, name: "Second")
    create(:third_party_tool_entry, category: first, name: "One")
    create(:third_party_tool_entry, category: first, name: "Two")
    create(:third_party_tool_entry, category: second, name: "Three")

    second.move("up")
    first.entries.last.move("up")

    get third_party_tools_path

    html = Nokogiri::HTML(response.body)
    tool_sections = html.css("main section.content-section").select { |sec| sec.at_css("ul.project-list") }
    expect(tool_sections.map { |sec| sec.at_css("h2").text }).to eq(%w[Second First])
    expect(html.css("ul.project-list > li a").map(&:text)).to eq(%w[Three Two One])
  end

  it "hides categories with no entries" do
    create(:third_party_tool_category, name: "Empty category")
    create(:third_party_tool_entry, category: create(:third_party_tool_category, name: "Full category"))

    get third_party_tools_path

    headings = Nokogiri::HTML(response.body).css("main section.content-section").select { |sec| sec.at_css("ul.project-list") }.map { |sec| sec.at_css("h2").text }
    expect(headings).to eq(["Full category"])
  end

  it "shows only published entries" do
    category = create(:third_party_tool_category, name: "Tools")
    create(:third_party_tool_entry, category: category, name: "Live")
    create(:third_party_tool_entry, :hidden, category: category, name: "Turned off")
    create(:third_party_tool_entry, :pending, category: category, name: "Waiting")
    create(:third_party_tool_entry, :rejected, category: category, name: "Declined")

    get third_party_tools_path

    expect(Nokogiri::HTML(response.body).css("ul.project-list li a").map(&:text)).to eq(["Live"])
    expect(response.body).not_to include("Turned off", "Waiting", "Declined")
  end

  it "still renders when there are no entries at all" do
    get third_party_tools_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("3rd Party Tools")
  end
end
