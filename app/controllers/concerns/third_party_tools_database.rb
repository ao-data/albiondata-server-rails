# 3rd party tools are site content, not regional market data, so they always
# live in the west database no matter which region's subdomain served the request.
module ThirdPartyToolsDatabase
  extend ActiveSupport::Concern

  DATABASE = :west

  included do
    around_action :use_third_party_tools_database
  end

  private

  def use_third_party_tools_database(&block)
    Multidb.use(DATABASE, &block)
  end
end
