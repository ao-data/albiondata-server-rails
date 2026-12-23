require "rails_helper"

RSpec.describe AdminTokenService do
  describe ".valid?" do
    it "accepts the configured token" do
      with_env("ADMIN_TOKEN" => "a-real-secret") do
        expect(described_class.valid?("a-real-secret")).to be(true)
      end
    end

    it "rejects a different token" do
      with_env("ADMIN_TOKEN" => "a-real-secret") do
        expect(described_class.valid?("a-real-secreT")).to be(false)
        expect(described_class.valid?("")).to be(false)
        expect(described_class.valid?(nil)).to be(false)
      end
    end

    it "rejects everything while ADMIN_TOKEN is the .env.sample default, even the default itself" do
      with_env("ADMIN_TOKEN" => described_class::DEFAULT_TOKEN) do
        expect(described_class.configured?).to be(false)
        expect(described_class.valid?(described_class::DEFAULT_TOKEN)).to be(false)
      end
    end

    it "rejects everything while ADMIN_TOKEN is unset or blank" do
      with_env("ADMIN_TOKEN" => nil) do
        expect(described_class.valid?("")).to be(false)
        expect(described_class.valid?(nil)).to be(false)
      end
      with_env("ADMIN_TOKEN" => "") do
        expect(described_class.valid?("")).to be(false)
      end
    end
  end

  it "keeps the default token in step with .env.sample" do
    sample_path = Rails.root.join(".env.sample")
    # .dockerignore leaves .env* files out of the image that CI runs specs in.
    skip ".env.sample is not in this checkout (e.g. the Docker image used by CI)" unless sample_path.exist?

    sample = sample_path.read
    expect(sample).to include("ADMIN_TOKEN=#{described_class::DEFAULT_TOKEN}")
  end

  describe ".valid_session_digest?" do
    it "accepts the digest of the current token and rejects it once the token changes" do
      digest = with_env("ADMIN_TOKEN" => "first-secret") { described_class.session_digest }

      with_env("ADMIN_TOKEN" => "first-secret") do
        expect(described_class.valid_session_digest?(digest)).to be(true)
      end
      with_env("ADMIN_TOKEN" => "second-secret") do
        expect(described_class.valid_session_digest?(digest)).to be(false)
      end
    end

    it "rejects every digest while the token is the default" do
      with_env("ADMIN_TOKEN" => described_class::DEFAULT_TOKEN) do
        expect(described_class.session_digest).to be_nil
        expect(described_class.valid_session_digest?(nil)).to be(false)
      end
    end
  end
end
