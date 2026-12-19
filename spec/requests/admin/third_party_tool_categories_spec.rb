require "rails_helper"

RSpec.describe "Admin 3rd party tool categories", :admin, :third_party_tools, type: :request do
  describe "when not signed in" do
    it "refuses every action" do
      category = create(:third_party_tool_category, name: "Untouched")

      get new_admin_third_party_tool_category_path
      expect(response).to redirect_to(admin_login_path)

      post admin_third_party_tool_categories_path, params: { third_party_tool_category: { name: "Nope" } }
      expect(response).to redirect_to(admin_login_path)

      patch admin_third_party_tool_category_path(category), params: { third_party_tool_category: { name: "Changed" } }
      expect(response).to redirect_to(admin_login_path)

      patch move_admin_third_party_tool_category_path(category, direction: "down")
      expect(response).to redirect_to(admin_login_path)

      delete admin_third_party_tool_category_path(category)
      expect(response).to redirect_to(admin_login_path)

      expect(ThirdPartyToolCategory.pluck(:name)).to eq(["Untouched"])
    end
  end

  describe "when signed in" do
    before { sign_in_admin }

    it "lists categories in order on the admin page" do
      create(:third_party_tool_category, name: "First category")
      create(:third_party_tool_category, name: "Second category")

      get admin_root_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("3rd Party Tool Categories", "3rd Party Entries")
      expect(response.body.index("First category")).to be < response.body.index("Second category")
    end

    it "renders the new form" do
      get new_admin_third_party_tool_category_path
      expect(response).to have_http_status(:ok)
      expect(response.body).to include('name="third_party_tool_category[name]"')
    end

    it "creates a category" do
      expect {
        post admin_third_party_tool_categories_path, params: { third_party_tool_category: { name: "Discord bots" } }
      }.to change(ThirdPartyToolCategory, :count).by(1)

      expect(response).to redirect_to(admin_root_path(anchor: "categories"))
      follow_redirect!
      expect(response.body).to include("Category &quot;Discord bots&quot; created.")
    end

    it "re-renders the form with errors when the name is blank" do
      expect {
        post admin_third_party_tool_categories_path, params: { third_party_tool_category: { name: "" } }
      }.not_to change(ThirdPartyToolCategory, :count)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Name can&#39;t be blank")
    end

    it "renders the edit form and updates a category" do
      category = create(:third_party_tool_category, name: "Old name")

      get edit_admin_third_party_tool_category_path(category)
      expect(response).to have_http_status(:ok)
      expect(response.body).to include('value="Old name"')

      patch admin_third_party_tool_category_path(category), params: { third_party_tool_category: { name: "New name" } }
      expect(response).to redirect_to(admin_root_path(anchor: "categories"))
      expect(category.reload.name).to eq("New name")
    end

    it "re-renders the edit form with errors on a duplicate name" do
      create(:third_party_tool_category, name: "Taken")
      category = create(:third_party_tool_category, name: "Mine")

      patch admin_third_party_tool_category_path(category), params: { third_party_tool_category: { name: "Taken" } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Name has already been taken")
      expect(category.reload.name).to eq("Mine")
    end

    it "reorders categories" do
      a = create(:third_party_tool_category, name: "A")
      create(:third_party_tool_category, name: "B")

      patch move_admin_third_party_tool_category_path(a, direction: "down")

      expect(response).to redirect_to(admin_root_path(anchor: "categories"))
      expect(ThirdPartyToolCategory.ordered.map(&:name)).to eq(%w[B A])
    end

    it "deletes an empty category" do
      category = create(:third_party_tool_category)

      expect { delete admin_third_party_tool_category_path(category) }.to change(ThirdPartyToolCategory, :count).by(-1)
      expect(response).to have_http_status(:see_other)
    end

    it "refuses to delete a category that has entries" do
      category = create(:third_party_tool_category, name: "Busy")
      create(:third_party_tool_entry, category: category)

      expect { delete admin_third_party_tool_category_path(category) }.not_to change(ThirdPartyToolCategory, :count)
      follow_redirect!
      expect(response.body).to include("could not be deleted")
    end
  end
end
