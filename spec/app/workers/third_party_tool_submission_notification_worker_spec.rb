require "rails_helper"

RSpec.describe ThirdPartyToolSubmissionNotificationWorker do
  it "delegates to ThirdPartyToolSubmissionNotificationService" do
    expect(ThirdPartyToolSubmissionNotificationService).to receive(:call).with(5, "https://aodp.example/admin")
    described_class.new.perform(5, "https://aodp.example/admin")
  end

  it "accepts jobs queued without an admin URL" do
    expect(ThirdPartyToolSubmissionNotificationService).to receive(:call).with(5, nil)
    described_class.new.perform(5)
  end
end
