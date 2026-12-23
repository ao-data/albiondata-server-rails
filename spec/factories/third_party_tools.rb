FactoryBot.define do
  factory :third_party_tool_category do
    sequence(:name) { |n| "Category #{n}" }
  end

  factory :third_party_tool_entry do
    association :category, factory: :third_party_tool_category
    sequence(:name) { |n| "Tool #{n}" }
    sequence(:url) { |n| "https://tool#{n}.example.com/" }
    description { "is a tool built on AODP prices." }

    trait :pending do
      status { "pending" }
      submitter_discord { "some_user" }
      submitter_ip { "198.51.100.7" }
      submitted_at { Time.current }
    end

    trait :hidden do
      status { "hidden" }
    end

    trait :rejected do
      status { "rejected" }
      submitter_discord { "some_user" }
      submitted_at { 1.day.ago }
      reviewed_at { Time.current }
    end
  end
end
