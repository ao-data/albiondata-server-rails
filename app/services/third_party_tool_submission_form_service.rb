# Invisible bot checks for the public 3rd party tool submission form.
#
# The form carries a signed token holding the time it was rendered. A
# submission is treated as automated when the hidden honeypot field is filled
# in or when it arrives sooner than MIN_SECONDS after the form was rendered.
class ThirdPartyToolSubmissionFormService
  HONEYPOT_FIELD = :website
  TOKEN_FIELD = :form_token
  MIN_SECONDS = 3
  TOKEN_LIFETIME = 1.day

  class << self
    def issue_token(now: Time.current)
      verifier.generate(now.to_i, expires_in: TOKEN_LIFETIME, purpose: :third_party_tool_submission)
    end

    # :ok, :bot (drop silently) or :expired (missing, tampered or too old: ask to retry)
    def check(params, now: Time.current)
      return :bot if params[HONEYPOT_FIELD].present?

      rendered_at = verifier.verified(params[TOKEN_FIELD].to_s, purpose: :third_party_tool_submission)
      return :expired unless rendered_at.is_a?(Integer)
      return :bot if now.to_i - rendered_at < MIN_SECONDS

      :ok
    end

    private

    def verifier
      Rails.application.message_verifier(:third_party_tool_submission)
    end
  end
end
