module Admin
  class ThirdPartyToolEntriesController < BaseController
    include ThirdPartyToolsDatabase

    before_action :set_entry, only: [:edit, :update, :destroy, :move]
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

    private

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
