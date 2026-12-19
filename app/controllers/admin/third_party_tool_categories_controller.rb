module Admin
  class ThirdPartyToolCategoriesController < BaseController
    include ThirdPartyToolsDatabase

    before_action :set_category, only: [:edit, :update, :destroy, :move]

    def new
      @category = ThirdPartyToolCategory.new
    end

    def create
      @category = ThirdPartyToolCategory.new(category_params)
      if @category.save
        redirect_to admin_root_path(anchor: "categories"), notice: "Category \"#{@category.name}\" created."
      else
        render :new, status: :unprocessable_content
      end
    end

    def edit
    end

    def update
      if @category.update(category_params)
        redirect_to admin_root_path(anchor: "categories"), notice: "Category \"#{@category.name}\" updated."
      else
        render :edit, status: :unprocessable_content
      end
    end

    def destroy
      if @category.destroy
        redirect_to admin_root_path(anchor: "categories"), notice: "Category \"#{@category.name}\" deleted.", status: :see_other
      else
        redirect_to admin_root_path(anchor: "categories"), alert: "Category \"#{@category.name}\" could not be deleted: #{@category.errors.full_messages.to_sentence}", status: :see_other
      end
    end

    def move
      @category.move(params[:direction])
      redirect_to admin_root_path(anchor: "categories"), status: :see_other
    end

    private

    def set_category
      @category = ThirdPartyToolCategory.find(params[:id])
    end

    def category_params
      params.require(:third_party_tool_category).permit(:name)
    end
  end
end
