# The scheduled export. It never deletes rows, and does nothing unless MONTHLY_EXPORTS_ENABLED=true.
class MarketHistoryMonthlyExporterWorker
  include Sidekiq::Job
  sidekiq_options queue: :low

  def perform(server_id)
    return unless MarketHistoryExportService.scheduled_runs_enabled?

    MarketHistoryExportService.export(server_id)

    # TODO: once the January 2027 run has been checked, replace the line above with this one to also delete the exported
    # rows. Update this worker's spec, and the notes here, in config/initializers/sidekiq.rb and in CLAUDE.md that say
    # nothing is deleted.
    # MarketHistoryExportService.export(server_id, nil, nil, true)
  end
end
