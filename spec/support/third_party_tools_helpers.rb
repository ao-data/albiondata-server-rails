module ThirdPartyToolsHelpers
  TEST_ADMIN_TOKEN = "spec-admin-token-0123456789abcdef".freeze

  def clean_third_party_tools
    ThirdPartyToolEntry.delete_all
    ThirdPartyToolCategory.delete_all
  end

  def with_env(vars)
    previous = vars.keys.to_h { |k| [k, ENV[k]] }
    vars.each { |k, v| ENV[k] = v }
    yield
  ensure
    previous.each { |k, v| ENV[k] = v }
  end

  def sign_in_admin
    post admin_login_path, params: { token: TEST_ADMIN_TOKEN }
  end
end

RSpec.configure do |config|
  config.include ThirdPartyToolsHelpers

  # Specs that touch the 3rd party tools tables (tagged :third_party_tools)
  # start and end with empty tables, since transactional fixtures are off.
  config.around(:each, :third_party_tools) do |example|
    clean_third_party_tools
    example.run
  ensure
    clean_third_party_tools
  end

  # Admin request specs sign in with a known token and must not trip the
  # login throttle, which counts against real Redis in the test env.
  config.around(:each, :admin) do |example|
    rack_attack_enabled = Rack::Attack.enabled
    Rack::Attack.enabled = false
    with_env("ADMIN_TOKEN" => ThirdPartyToolsHelpers::TEST_ADMIN_TOKEN) { example.run }
  ensure
    Rack::Attack.enabled = rack_attack_enabled
  end
end

module ThirdPartyToolSubmissionHelpers
  # Form fields as a person filling in the public form would send them,
  # with a token issued long enough ago to pass the minimum-time check.
  def submission_form_params(entry_attrs = {}, rendered_at: 10.seconds.ago, **extra)
    {
      ThirdPartyToolSubmissionFormService::TOKEN_FIELD => ThirdPartyToolSubmissionFormService.issue_token(now: rendered_at),
      ThirdPartyToolSubmissionFormService::HONEYPOT_FIELD => "",
      third_party_tool_entry: entry_attrs
    }.merge(extra)
  end
end

RSpec.configure do |config|
  config.include ThirdPartyToolSubmissionHelpers
end
