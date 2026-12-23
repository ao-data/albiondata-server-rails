require "rails_helper"
require "rake"

RSpec.describe "aodp:third_party_tools:import", :third_party_tools do
  before(:all) do
    Rails.application.load_tasks unless Rake::Task.task_defined?("aodp:third_party_tools:import")
  end

  let(:task) { Rake::Task["aodp:third_party_tools:import"] }

  before do
    # The test database is built from schema.rb, so the category data migration has not run.
    create(:third_party_tool_category, name: "Sites and tools built on AODP")
    create(:third_party_tool_category, name: "Sites / Projects not related to AODP")
    task.reenable
  end

  def run_task
    expect { task.invoke }.to output.to_stdout
  end

  it "imports every entry from the old static page into its category, in page order" do
    run_task

    built_on = ThirdPartyToolCategory.find_by!(name: "Sites and tools built on AODP")
    unrelated = ThirdPartyToolCategory.find_by!(name: "Sites / Projects not related to AODP")

    expect(built_on.entries.count).to eq(31)
    expect(unrelated.entries.count).to eq(3)
    expect(built_on.entries.first.name).to eq("Albion Free Market")
    expect(built_on.entries.last.name).to eq("Albion Manager")
    expect(built_on.entries.pluck(:position)).to eq((0...31).to_a)
    expect(unrelated.entries.map(&:name)).to eq(["Albion Online Stats - DPS tracker", "Avalon Tracker", "Albion Log"])

    royal_forge = built_on.entries.find_by!(name: "Royal Forge")
    expect(royal_forge.description).to include("tier & enchantment selectors")
    expect(built_on.entries.find_by!(name: "AO MCT").description).to start_with(": check exactly")
    expect(unrelated.entries.first.description).to be_nil
  end

  it "is safe to run twice" do
    run_task
    task.reenable
    run_task

    expect(ThirdPartyToolEntry.count).to eq(34)
  end
end
