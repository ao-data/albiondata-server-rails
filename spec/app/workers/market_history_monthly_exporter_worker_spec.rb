require 'rails_helper'

RSpec.describe MarketHistoryMonthlyExporterWorker, type: :worker do
  after { ENV.delete('MONTHLY_EXPORTS_ENABLED') }

  it 'exports the default month without deleting when enabled' do
    ENV['MONTHLY_EXPORTS_ENABLED'] = 'true'
    expect(MarketHistoryExportService).to receive(:export).with('west')
    subject.perform('west')
  end

  [nil, '', 'false'].each do |value|
    it "does nothing when MONTHLY_EXPORTS_ENABLED is #{value.inspect}" do
      ENV['MONTHLY_EXPORTS_ENABLED'] = value
      expect(MarketHistoryExportService).not_to receive(:export)
      subject.perform('west')
    end
  end
end
