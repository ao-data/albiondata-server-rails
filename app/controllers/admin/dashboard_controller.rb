module Admin
  class DashboardController < BaseController
    include ThirdPartyToolsDatabase

    def index
      @categories = ThirdPartyToolCategory.ordered.includes(:entries).to_a
    end
  end
end
