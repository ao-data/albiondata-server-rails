require "rails_helper"

RSpec.describe AdminPath do
  describe ".parse" do
    it "defaults to admin when unset or blank" do
      expect(described_class.parse(nil)).to eq("admin")
      expect(described_class.parse("  ")).to eq("admin")
    end

    it "accepts a plain path, ignoring case and surrounding slashes" do
      expect(described_class.parse("Secret-Admin_2")).to eq("secret-admin_2")
      expect(described_class.parse("/manage/aodp/")).to eq("manage/aodp")
      expect(described_class.parse("manage//aodp")).to eq("manage/aodp")
    end

    ["../admin", "admin page", "admin?x=1", "admin.json", "%2e%2e"].each do |value|
      it "falls back to admin for #{value.inspect}" do
        expect { expect(described_class.parse(value)).to eq("admin") }.to output(/ignoring invalid ADMIN_PATH/).to_stderr
      end
    end
  end

  it "mounts the admin pages and login throttle at the configured path" do
    path = Rails.application.config.x.admin_path
    expect(Rails.application.routes.url_helpers.admin_login_path).to eq("/#{path}/login")
    expect("/#{path}/login").to match(ADMIN_LOGIN_PATH)
  end
end
