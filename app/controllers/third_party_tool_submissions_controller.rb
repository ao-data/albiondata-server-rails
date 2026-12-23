class ThirdPartyToolSubmissionsController < ApplicationController
  include ThirdPartyToolsDatabase

  skip_around_action :run_using_database

  THANK_YOU = "Thanks! Your site was submitted and will appear on this page once an admin has reviewed it.".freeze

  def create
    case ThirdPartyToolSubmissionFormService.check(params)
    when :bot
      Rails.logger.info("[ThirdPartyToolSubmissions] dropped automated submission from #{request.remote_ip}")
      return redirect_to third_party_tools_path(anchor: "submit"), flash: { submission_notice: THANK_YOU }
    when :expired
      @submission = ThirdPartyToolEntry.new(submission_params)
      flash.now[:submission_alert] = "The form expired. Please check your details and submit again."
      return render_page(:unprocessable_content)
    end

    @submission = ThirdPartyToolEntry.new(submission_params.merge(
      status: "pending",
      submitter_ip: request.remote_ip,
      submitted_at: Time.current
    ))

    if @submission.save(context: :submission)
      ThirdPartyToolSubmissionNotificationWorker.perform_async(@submission.id, trusted_admin_url)
      redirect_to third_party_tools_path(anchor: "submit"), flash: { submission_notice: THANK_YOU }
    else
      render_page(:unprocessable_content)
    end
  end

  private

  # The admin link for the Discord message, built from this request's host.
  # Only trusted while Rails is checking Host headers (config.hosts, set from
  # APP_DOMAIN in production); otherwise a forged Host could plant its own link.
  def trusted_admin_url
    admin_root_url if Rails.application.config.hosts.present?
  end

  def submission_params
    params.fetch(:third_party_tool_entry, {}).permit(:third_party_tool_category_id, :name, :url, :description, :submitter_discord)
  end

  def render_page(status)
    @categories = ThirdPartyToolCategory.ordered.includes(:published_entries).to_a
    render "pages/third_party_tools", status: status
  end
end
