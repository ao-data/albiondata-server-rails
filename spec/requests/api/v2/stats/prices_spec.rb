require 'rails_helper'

RSpec.describe 'GET /api/v2/stats/prices/:id', type: :request do
  let(:market_data_service) { instance_double(MarketDataService) }
  let(:sorted_results) { [{ item_id: 1, city: 'Thetford', quality: 'high', sell_price_min: 100, sell_price_min_date: '2022-01-01', sell_price_max: 200, sell_price_max_date: '2022-01-02', buy_price_min: 50, buy_price_min_date: '2022-01-03', buy_price_max: 150, buy_price_max_date: '2022-01-04' }] }

  before do
    allow(MarketDataService).to receive(:new).and_return(market_data_service)
    allow(market_data_service).to receive(:get_stats).and_return(sorted_results)
  end

  context 'when format is json' do
    it 'returns market data as json' do
      get '/api/v2/stats/prices/T4_BAG'

      expect(response).to have_http_status(:success)
      expect(JSON.parse(response.body)).to eq(sorted_results.map(&:deep_stringify_keys))
    end

    it 'scopes the service call to the server it was requested on, so cached results do not cross regions' do
      host! 'europe.albion-online-data.com'
      get '/api/v2/stats/prices/T4_BAG'

      expect(market_data_service).to have_received(:get_stats).with(hash_including(server_id: 'europe'))
    end
  end

  context 'when format is xml' do
    it 'returns market data as xml' do
      get '/api/v2/stats/prices/T4_BAG.xml'

      expect(response).to have_http_status(:success)
      expected_result = <<-EOD
<?xml version="1.0"?>
<ArrayOfMarketResponse xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xmlns:xsd="http://www.w3.org/2001/XMLSchema">
  <MarketResponse>
    <ItemTypeId>1</ItemTypeId>
    <City>Thetford</City>
    <QualityLevel>high</QualityLevel>
    <SellPriceMin>100</SellPriceMin>
    <SellPriceMinDate>2022-01-01</SellPriceMinDate>
    <SellPriceMax>200</SellPriceMax>
    <SellPriceMaxDate>2022-01-02</SellPriceMaxDate>
    <BuyPriceMin>50</BuyPriceMin>
    <BuyPriceMinDate>2022-01-03</BuyPriceMinDate>
    <BuyPriceMax>150</BuyPriceMax>
    <BuyPriceMaxDate>2022-01-04</BuyPriceMaxDate>
  </MarketResponse>
</ArrayOfMarketResponse>
      EOD
      expect(response.body).to eq(expected_result)
    end
  end

  context 'when format is requested via the documented format query param' do
    it 'returns market data as xml' do
      get '/api/v2/stats/prices/T4_BAG', params: { format: 'xml' }

      expect(response).to have_http_status(:success)
      expect(response.media_type).to eq('application/xml')
      expect(response.body).to start_with('<?xml version="1.0"?>')
    end
  end

  context 'when service raises an error' do
    it 'returns a 500 status code' do
      allow(market_data_service).to receive(:get_stats).and_raise(StandardError)

      get '/api/v2/stats/prices/T4_BAG'

      expect(response).to have_http_status(:internal_server_error)
    end
  end

  context 'when format is html' do
    it 'does not raise and returns a non-500 response' do
      get '/api/v2/stats/prices/T4_BAG.html'

      expect(response).not_to have_http_status(:internal_server_error)
    end
  end

  context 'when locations is passed as an array-style query param' do
    it 'returns market data as json' do
      get '/api/v2/stats/prices/T4_BAG', params: { locations: ['Caerleon', 'Martlock'] }

      expect(response).to have_http_status(:success)
      expect(JSON.parse(response.body)).to eq(sorted_results.map(&:deep_stringify_keys))
    end
  end
end
