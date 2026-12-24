# The scheduled export. It never deletes rows, and does nothing unless MONTHLY_EXPORTS_ENABLED=true.
class MarketHistoryMonthlyExporterWorker
  include Sidekiq::Job
  sidekiq_options queue: :low

  def perform(server_id)
    return unless MarketHistoryExportService.scheduled_runs_enabled?

    MarketHistoryExportService.export(server_id)
  end
end
