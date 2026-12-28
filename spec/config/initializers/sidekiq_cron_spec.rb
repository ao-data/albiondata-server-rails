require 'rails_helper'

# Reads the list from config, since other specs flush the Redis that holds the registered jobs.
RSpec.describe 'monthly cron jobs' do
  def job(name)
    Rails.configuration.x.cron_jobs.find { |job| job['name'] == name }
  end

  def next_run(job)
    Fugit.parse_cron(job['cron']).next_time(Time.utc(2027, 1, 1)).to_utc_time
  end

  %w[west east europe].each do |server_id|
    it "exports #{server_id} market history at midnight UTC on the 2nd" do
      export = job("market-history-export-#{server_id}")
      expect(export).to include('class' => 'MarketHistoryMonthlyExporterWorker', 'args' => server_id)
      expect(next_run(export)).to eq(Time.utc(2027, 1, 2))
    end

    it "copies the #{server_id} daily backup at midnight UTC on the 3rd" do
      copy = job("monthly-backup-copy-#{server_id}")
      expect(copy).to include('class' => 'MonthlyBackupCopyWorker', 'args' => server_id)
      expect(next_run(copy)).to eq(Time.utc(2027, 1, 3))
    end
  end

  it 'has only valid jobs' do
    Rails.configuration.x.cron_jobs.each { |job| expect(Sidekiq::Cron::Job.new(job)).to be_valid }
  end
end
