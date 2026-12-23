require "rails_helper"

RSpec.describe ThirdPartyToolSubmissionNotificationWorker do
  it "delegates to ThirdPartyToolSubmissionNotificationService" do
    expect(ThirdPartyToolSubmissionNotificationService).to receive(:call).with(5, "https://aodp.example/admin")
    described_class.new.perform(5, "https://aodp.example/admin")
  end
end
