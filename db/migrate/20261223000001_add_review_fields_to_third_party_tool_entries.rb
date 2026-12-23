class AddReviewFieldsToThirdPartyToolEntries < ActiveRecord::Migration[7.1]
  def change
    change_table :third_party_tool_entries, bulk: true do |t|
      # pending (submitted, unreviewed) / published / hidden (turned off) / rejected
      t.string :status, null: false, default: "published", limit: 16
      t.string :submitter_discord, limit: 64
      t.string :submitter_ip, limit: 64
      t.datetime :submitted_at
      t.datetime :reviewed_at
      t.index :status
    end
  end
end
