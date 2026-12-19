module Admin
  class BaseController < ApplicationController
    SESSION_KEY = :admin_token_digest

    skip_around_action :run_using_database
    before_action :require_admin

    layout "admin"

    private

    def admin_signed_in?
      AdminTokenService.valid_session_digest?(session[SESSION_KEY])
    end
    helper_method :admin_signed_in?

    def require_admin
      return if admin_signed_in?

      session.delete(SESSION_KEY)
      redirect_to admin_login_path
    end
  end
end
