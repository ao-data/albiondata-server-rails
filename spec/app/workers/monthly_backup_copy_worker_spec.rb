require 'rails_helper'

RSpec.describe MonthlyBackupCopyWorker, type: :worker do
  before { ENV['MONTHLY_EXPORTS_ENABLED'] = 'true' }
  after { ENV.delete('MONTHLY_EXPORTS_ENABLED') }

  [nil, '', 'false'].each do |value|
    it "does nothing when MONTHLY_EXPORTS_ENABLED is #{value.inspect}" do
      ENV['MONTHLY_EXPORTS_ENABLED'] = value
      expect(MarketHistoryExportService).not_to receive(:copy_daily_to_monthly)
      subject.perform('west')
    end
  end

  it 'copies the latest daily for the server' do
    expect(MarketHistoryExportService).to receive(:copy_daily_to_monthly).with('west')
    subject.perform('west')
  end

  it 'finishes when the monthly file already exists' do
    allow(MarketHistoryExportService).to receive(:copy_daily_to_monthly).and_raise(MarketHistoryExportService::AlreadyExistsError)
    expect { subject.perform('west') }.not_to raise_error
  end

  it 'raises other errors so Sidekiq retries' do
    allow(MarketHistoryExportService).to receive(:copy_daily_to_monthly).and_raise(MarketHistoryExportService::ExportError)
    expect { subject.perform('west') }.to raise_error(MarketHistoryExportService::ExportError)
  end
end
