FactoryBot.define do
  factory :third_party_tool_category do
    sequence(:name) { |n| "Category #{n}" }
  end

  factory :third_party_tool_entry do
    association :category, factory: :third_party_tool_category
    sequence(:name) { |n| "Tool #{n}" }
    sequence(:url) { |n| "https://tool#{n}.example.com/" }
    description { "is a tool built on AODP prices." }
  end
end
