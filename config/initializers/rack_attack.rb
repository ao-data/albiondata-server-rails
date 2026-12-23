# Use Redis for Rack::Attack throttle storage when URL is set; otherwise use Rails cache
# (e.g. during assets:precompile or when Redis is not configured).
if ENV['RACKATTACK_REDIS_URL'].to_s.strip.present?
  Rack::Attack.cache.store = ActiveSupport::Cache::RedisCacheStore.new(url: ENV['RACKATTACK_REDIS_URL'])
elsif defined?(Rails) && Rails.respond_to?(:cache)
  Rack::Attack.cache.store = Rails.cache
else
  Rack::Attack.cache.store = ActiveSupport::Cache::MemoryStore.new
end

Rack::Attack.throttle("pow/1m", limit: ENV['THROTTLE_POW_1MIN'].to_i, period: 1.minute) do |req|
  if req.path == '/pow'
    req.ip
  end
end

Rack::Attack.throttle('pow/1h', limit: ENV['THROTTLE_POW_1HOUR'].to_i, period: 1.hour) do |req|
  if req.path == '/pow'
    req.ip
  end
end

Rack::Attack.throttle('pow/1d', limit: ENV['THROTTLE_POW_1DAY'].to_i, period: 1.day) do |req|
  if req.path == '/pow'
    req.ip
  end
end

Rack::Attack.throttle('apiv2/1m', limit: ENV['THROTTLE_API_1MIN'].to_i, period: 1.minute) do |req|
  if req.path.start_with?('/api/v2/')
    req.ip
  end
end

Rack::Attack.throttle('apiv2/5m', limit: ENV['THROTTLE_API_5MIN'].to_i, period: 5.minutes) do |req|
  if req.path.start_with?('/api/v2/')
    req.ip
  end
end

# Slow down guessing of ADMIN_TOKEN. The login lives under ADMIN_PATH (see
# admin_path.rb). The path is normalised (case, repeated or trailing slashes, a
# format suffix) so variants that still route to the login action are counted too.
ADMIN_LOGIN_PATH = %r{\A/#{Regexp.escape(Rails.application.config.x.admin_path)}/login(\.[^/]*)?\z}
Rack::Attack.throttle('admin-login/1m', limit: (ENV['THROTTLE_ADMIN_LOGIN_1MIN'].presence || 10).to_i, period: 1.minute) do |req|
  path = req.path.to_s.downcase.squeeze('/').chomp('/')
  if req.post? && path.match?(ADMIN_LOGIN_PATH)
    req.ip
  end
end

# Limit public 3rd party tool submissions (POST /3rd-party-tools) per IP.
TOOL_SUBMISSION_PATH = %r{\A/3rd-party-tools(\.[^/]*)?\z}
Rack::Attack.throttle('tool-submissions/1h', limit: (ENV['THROTTLE_TOOL_SUBMISSIONS_1HOUR'].presence || 3).to_i, period: 1.hour) do |req|
  path = req.path.to_s.downcase.squeeze('/').chomp('/')
  if req.post? && path.match?(TOOL_SUBMISSION_PATH)
    req.ip
  end
end

unless Rails.env.test?
  Rack::Attack.throttle('apiv2-non-gzip/5m', limit: 1, period: 5.minutes) do |req|
    if req.path.start_with?('/api/v2/')
      if !req.env.include?('HTTP_ACCEPT_ENCODING') || (req.env['HTTP_ACCEPT_ENCODING'].split(',') & ['gzip', 'deflate', 'br', 'zstd']).size == 0
        req.ip
      end
    end
  end
end

Rack::Attack.throttled_responder = lambda do |request|
  matched = request.env['rack.attack.matched']
  match_data = request.env['rack.attack.match_data']
  now = match_data[:epoch_time]

  headers = {
    'RateLimit-Limit' => match_data[:limit].to_s,
    'RateLimit-Remaining' => '0',
    'RateLimit-Reset' => (now + (match_data[:period] - now % match_data[:period])).to_s
  }

  if matched == 'apiv2-non-gzip/5m'
    [ 429, headers, ["Throttled, be nice to the server, use compression (gzip, deflate, etc)! Throttle resets at #{Time.at(now + (match_data[:period] - now % match_data[:period]))}!\n"]]
  else
    [ 429, headers, ["Throttled, slow down! You exceeded the throttle #{matched} that limits requests to #{match_data[:limit]} per #{match_data[:period]} seconds! Throttle resets at #{Time.at(now + (match_data[:period] - now % match_data[:period]))}!\n"]]
  end
end
