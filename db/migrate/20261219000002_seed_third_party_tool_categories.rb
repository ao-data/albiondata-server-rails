# Creates the categories that the static 3rd party tools page was split into.
# Entries were imported separately by a one-off rake task (since removed) and are now managed in the admin.
class SeedThirdPartyToolCategories < ActiveRecord::Migration[7.1]
  CATEGORIES = [
    "Sites and tools built on AODP",
    "Sites / Projects not related to AODP"
  ].freeze

  def up
    now = connection.quote(Time.current.utc.to_fs(:db))
    CATEGORIES.each_with_index do |name, position|
      quoted = connection.quote(name)
      execute(<<~SQL)
        INSERT INTO third_party_tool_categories (name, position, created_at, updated_at)
        SELECT #{quoted}, #{position}, #{now}, #{now} FROM DUAL
        WHERE NOT EXISTS (SELECT 1 FROM third_party_tool_categories WHERE name = #{quoted})
      SQL
    end
  end

  def down
    names = CATEGORIES.map { |n| connection.quote(n) }.join(", ")
    execute("DELETE FROM third_party_tool_categories WHERE name IN (#{names})")
  end
end
