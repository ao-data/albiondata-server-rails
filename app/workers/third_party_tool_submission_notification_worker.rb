class ThirdPartyToolSubmissionNotificationWorker
  include Sidekiq::Job

  def perform(entry_id)
    ThirdPartyToolSubmissionNotificationService.call(entry_id)
  end
end
