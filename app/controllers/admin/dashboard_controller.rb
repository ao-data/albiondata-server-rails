module Admin
  class DashboardController < BaseController
    include ThirdPartyToolsDatabase

    def index
      @categories = ThirdPartyToolCategory.ordered.includes(:listed_entries).to_a
      @pending_entries = ThirdPartyToolEntry.pending.includes(:category).order(:submitted_at, :id).to_a
      @rejected_entries = ThirdPartyToolEntry.rejected.includes(:category).order(reviewed_at: :desc, id: :desc).to_a
    end
  end
end
