module Admin
  class ThirdPartyToolEntriesController < BaseController
    include ThirdPartyToolsDatabase

    before_action :set_entry, only: [:edit, :update, :destroy, :move, :update_status]
    before_action :set_categories, only: [:new, :create, :edit, :update]

    def new
      @entry = ThirdPartyToolEntry.new(third_party_tool_category_id: params[:category_id])
    end

    def create
      @entry = ThirdPartyToolEntry.new(entry_params)
      if @entry.save
        redirect_to admin_root_path(anchor: "entries"), notice: "Entry \"#{@entry.name}\" created."
      else
        render :new, status: :unprocessable_content
      end
    end

    def edit
    end

    def update
      if @entry.update(entry_params)
        redirect_to admin_root_path(anchor: "entries"), notice: "Entry \"#{@entry.name}\" updated."
      else
        render :edit, status: :unprocessable_content
      end
    end

    def destroy
      @entry.destroy!
      redirect_to admin_root_path(anchor: "entries"), notice: "Entry \"#{@entry.name}\" deleted.", status: :see_other
    end

    def move
      @entry.move(params[:direction])
      redirect_to admin_root_path(anchor: "entries"), status: :see_other
    end

    # Approve / reject a submission, or hide / re-publish a listed entry.
    def update_status
      status = params[:status].to_s
      unless ThirdPartyToolEntry::STATUSES.include?(status)
        return redirect_to admin_root_path(anchor: "entries"), alert: "Unknown status.", status: :see_other
      end

      reviewed = @entry.pending? && status != "pending"
      @entry.status = status
      @entry.reviewed_at = Time.current if reviewed
      if @entry.save
        redirect_to admin_root_path(anchor: status_anchor(status)), notice: "Entry \"#{@entry.name}\" is now #{status}.", status: :see_other
      else
        redirect_to admin_root_path(anchor: "entries"), alert: "Entry \"#{@entry.name}\" could not be updated: #{@entry.errors.full_messages.to_sentence}", status: :see_other
      end
    end

    private

    def status_anchor(status)
      { "pending" => "pending", "rejected" => "rejected" }.fetch(status, "entries")
    end

    def set_entry
      @entry = ThirdPartyToolEntry.find(params[:id])
    end

    def set_categories
      @categories = ThirdPartyToolCategory.ordered.to_a
    end

    def entry_params
      params.require(:third_party_tool_entry).permit(:third_party_tool_category_id, :name, :url, :description)
    end
  end
end
