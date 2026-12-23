# Where the admin pages are mounted, from ENV['ADMIN_PATH'] (default "admin").
# Read once at boot: routes (config/routes.rb) and the login throttle
# (config/initializers/rack_attack.rb) both use Rails.application.config.x.admin_path.
module AdminPath
  DEFAULT = "admin".freeze
  # One or more path segments of letters, digits, "-" and "_", e.g. "admin" or "manage/aodp".
  FORMAT = %r{\A[a-z0-9_-]+(/[a-z0-9_-]+)*\z}

  # Returns the path without slashes, lowercased; falls back to DEFAULT when
  # the value is blank or not a plain path.
  def self.parse(value)
    path = value.to_s.strip.downcase.squeeze("/").delete_prefix("/").delete_suffix("/")
    return DEFAULT if path.empty?
    return path if path.match?(FORMAT)

    warn "[AdminPath] ignoring invalid ADMIN_PATH #{value.inspect}; using #{DEFAULT.inspect}"
    DEFAULT
  end
end

Rails.application.config.x.admin_path = AdminPath.parse(ENV["ADMIN_PATH"])
