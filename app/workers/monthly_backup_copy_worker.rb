# Does nothing unless MONTHLY_EXPORTS_ENABLED=true.
class MonthlyBackupCopyWorker
  include Sidekiq::Job
  sidekiq_options queue: :low

  def perform(server_id)
    return unless MarketHistoryExportService.scheduled_runs_enabled?

    MarketHistoryExportService.copy_daily_to_monthly(server_id)
  rescue MarketHistoryExportService::AlreadyExistsError => e
    # Already copied by hand or by an earlier attempt, so there is nothing to retry.
    Sidekiq.logger.info("MonthlyBackupCopyWorker: #{e.message}")
  end
end
