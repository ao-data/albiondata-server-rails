class ThirdPartyToolSubmissionNotificationWorker
  include Sidekiq::Job

  def perform(entry_id, admin_url)
    ThirdPartyToolSubmissionNotificationService.call(entry_id, admin_url)
  end
end
