require "rails_helper"

RSpec.describe ThirdPartyToolSubmissionFormService do
  let(:now) { Time.current }

  def check(token:, honeypot: "")
    described_class.check({ form_token: token, website: honeypot }, now: now)
  end

  it "accepts a form submitted a few seconds after it was rendered" do
    expect(check(token: described_class.issue_token(now: now - 10))).to eq(:ok)
  end

  it "treats a filled-in honeypot as a bot" do
    expect(check(token: described_class.issue_token(now: now - 10), honeypot: "http://spam.example")).to eq(:bot)
  end

  it "treats a submission faster than the minimum time as a bot" do
    expect(check(token: described_class.issue_token(now: now - 1))).to eq(:bot)
  end

  it "asks to retry when the token is missing, tampered with or expired" do
    expect(check(token: nil)).to eq(:expired)
    expect(check(token: "#{described_class.issue_token(now: now - 10)}x")).to eq(:expired)

    old = described_class.issue_token(now: now - 2.days)
    Timecop.travel(now + 2.days) { expect(described_class.check({ form_token: old }, now: Time.current)).to eq(:expired) }
  end
end
