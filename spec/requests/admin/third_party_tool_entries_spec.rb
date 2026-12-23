require "rails_helper"

RSpec.describe "Admin 3rd party tool entries", :admin, :third_party_tools, type: :request do
  let!(:category) { create(:third_party_tool_category, name: "Built on AODP") }
  let!(:other_category) { create(:third_party_tool_category, name: "Not related") }

  let(:valid_params) do
    {
      third_party_tool_entry: {
        third_party_tool_category_id: category.id,
        name: "Market Helper",
        url: "https://market-helper.example.com/",
        description: "is a market helper."
      }
    }
  end

  describe "when not signed in" do
    it "refuses every action" do
      entry = create(:third_party_tool_entry, category: category, name: "Untouched")

      get new_admin_third_party_tool_entry_path
      expect(response).to redirect_to(admin_login_path)

      post admin_third_party_tool_entries_path, params: valid_params
      expect(response).to redirect_to(admin_login_path)

      patch admin_third_party_tool_entry_path(entry), params: { third_party_tool_entry: { name: "Changed" } }
      expect(response).to redirect_to(admin_login_path)

      patch move_admin_third_party_tool_entry_path(entry, direction: "up")
      expect(response).to redirect_to(admin_login_path)

      delete admin_third_party_tool_entry_path(entry)
      expect(response).to redirect_to(admin_login_path)

      expect(ThirdPartyToolEntry.pluck(:name)).to eq(["Untouched"])
    end
  end

  describe "when signed in" do
    before { sign_in_admin }

    it "lists entries under their categories on the admin page" do
      create(:third_party_tool_entry, category: category, name: "Tool One")
      create(:third_party_tool_entry, category: other_category, name: "Tool Two")

      get admin_root_path

      body = response.body
      expect(body.index("Tool One")).to be_between(body.index("<h3 id=\"entries_third_party_tool_category_#{category.id}\""), body.index("<h3 id=\"entries_third_party_tool_category_#{other_category.id}\""))
      expect(body.index("Tool Two")).to be > body.index("<h3 id=\"entries_third_party_tool_category_#{other_category.id}\"")
    end

    it "renders the new form with every category and the requested one preselected" do
      get new_admin_third_party_tool_entry_path(category_id: other_category.id)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('name="third_party_tool_entry[name]"', 'name="third_party_tool_entry[url]"', 'name="third_party_tool_entry[description]"')
      expect(response.body).to include(%(<option value="#{category.id}">Built on AODP</option>))
      expect(response.body).to include(%(<option selected="selected" value="#{other_category.id}">Not related</option>))
    end

    it "creates an entry at the end of its category" do
      create(:third_party_tool_entry, category: category)

      expect { post admin_third_party_tool_entries_path, params: valid_params }.to change(ThirdPartyToolEntry, :count).by(1)

      expect(response).to redirect_to(admin_root_path(anchor: "entries"))
      entry = ThirdPartyToolEntry.find_by!(name: "Market Helper")
      expect(entry.category).to eq(category)
      expect(entry.position).to eq(1)
      expect(entry.description).to eq("is a market helper.")
    end

    it "re-renders the form with errors for an invalid entry" do
      params = valid_params.deep_merge(third_party_tool_entry: { name: "", url: "javascript:alert(1)" })

      expect { post admin_third_party_tool_entries_path, params: params }.not_to change(ThirdPartyToolEntry, :count)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Name can&#39;t be blank", "Url must be a full http:// or https:// URL")
    end

    it "renders the edit form and updates an entry, including moving it to another category" do
      entry = create(:third_party_tool_entry, category: category, name: "Old")
      existing = create(:third_party_tool_entry, category: other_category)

      get edit_admin_third_party_tool_entry_path(entry)
      expect(response).to have_http_status(:ok)
      expect(response.body).to include('value="Old"')

      patch admin_third_party_tool_entry_path(entry), params: {
        third_party_tool_entry: { name: "New", third_party_tool_category_id: other_category.id }
      }

      expect(response).to redirect_to(admin_root_path(anchor: "entries"))
      entry.reload
      expect(entry.name).to eq("New")
      expect(entry.category).to eq(other_category)
      expect(entry.position).to eq(existing.position + 1)
    end

    it "re-renders the edit form with errors for an invalid update" do
      entry = create(:third_party_tool_entry, category: category, url: "https://kept.example.com/")

      patch admin_third_party_tool_entry_path(entry), params: { third_party_tool_entry: { url: "not a url" } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Url ")
      expect(entry.reload.url).to eq("https://kept.example.com/")
    end

    it "reorders entries within a category" do
      create(:third_party_tool_entry, category: category, name: "A")
      b = create(:third_party_tool_entry, category: category, name: "B")

      patch move_admin_third_party_tool_entry_path(b, direction: "up")

      expect(response).to redirect_to(admin_root_path(anchor: "entries"))
      expect(category.entries.reload.map(&:name)).to eq(%w[B A])
    end

    it "deletes an entry" do
      entry = create(:third_party_tool_entry, category: category)

      expect { delete admin_third_party_tool_entry_path(entry) }.to change(ThirdPartyToolEntry, :count).by(-1)
      expect(response).to have_http_status(:see_other)
    end
  end
end
