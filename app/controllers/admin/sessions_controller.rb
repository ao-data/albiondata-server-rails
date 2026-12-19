module Admin
  class SessionsController < BaseController
    skip_before_action :require_admin

    def new
      redirect_to admin_root_path if admin_signed_in?
    end

    def create
      unless AdminTokenService.configured?
        Rails.logger.warn("[Admin::SessionsController] login refused: ADMIN_TOKEN is unset or still the default value")
        flash.now[:alert] = "Admin login is disabled until ADMIN_TOKEN is set to something other than its default value."
        return render :new, status: :unprocessable_content
      end

      if AdminTokenService.valid?(params[:token])
        reset_session
        session[SESSION_KEY] = AdminTokenService.session_digest
        redirect_to admin_root_path, notice: "Signed in."
      else
        flash.now[:alert] = "Invalid token."
        render :new, status: :unprocessable_content
      end
    end

    def destroy
      reset_session
      redirect_to admin_login_path, notice: "Signed out.", status: :see_other
    end
  end
end
