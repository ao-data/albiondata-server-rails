# Checks the admin token against ENV['ADMIN_TOKEN'].
#
# Admin login is refused while ADMIN_TOKEN is unset or still the placeholder
# value shipped in .env.sample, so an operator has to set a real token before
# the admin pages can be used.
class AdminTokenService
  DEFAULT_TOKEN = "CHANGE_ME_TO_A_RANDOM_ADMIN_TOKEN".freeze

  class << self
    def configured_token
      ENV["ADMIN_TOKEN"].to_s
    end

    def configured?
      token = configured_token
      token.present? && token != DEFAULT_TOKEN
    end

    def valid?(candidate)
      return false unless configured?
      return false if candidate.blank?

      ActiveSupport::SecurityUtils.secure_compare(candidate.to_s, configured_token)
    end

    # Stored in the session instead of the token itself. Changing ADMIN_TOKEN
    # changes the digest, which signs out every existing admin session.
    def session_digest
      return nil unless configured?

      Digest::SHA256.hexdigest("aodp-admin:#{configured_token}")
    end

    def valid_session_digest?(digest)
      expected = session_digest
      expected.present? && digest.present? && ActiveSupport::SecurityUtils.secure_compare(digest.to_s, expected)
    end
  end
end
