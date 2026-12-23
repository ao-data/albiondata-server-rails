require "rails_helper"

RSpec.describe "Admin sign in", type: :request do
  describe "with a real ADMIN_TOKEN", :admin do
    it "redirects to the login page when not signed in" do
      get admin_root_path
      expect(response).to redirect_to(admin_login_path)
    end

    it "renders the login form" do
      get admin_login_path
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Admin token")
      expect(response.body).to include('name="token"')
    end

    it "signs in with the correct token" do
      post admin_login_path, params: { token: ThirdPartyToolsHelpers::TEST_ADMIN_TOKEN }
      expect(response).to redirect_to(admin_root_path)

      get admin_root_path
      expect(response).to have_http_status(:ok)
    end

    it "refuses a wrong token" do
      post admin_login_path, params: { token: "wrong" }
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Invalid token.")

      get admin_root_path
      expect(response).to redirect_to(admin_login_path)
    end

    it "signs out" do
      sign_in_admin
      delete admin_logout_path
      expect(response).to redirect_to(admin_login_path)

      get admin_root_path
      expect(response).to redirect_to(admin_login_path)
    end

    it "ends the session when ADMIN_TOKEN is changed" do
      sign_in_admin
      with_env("ADMIN_TOKEN" => "a-new-token-after-rotation") do
        get admin_root_path
        expect(response).to redirect_to(admin_login_path)
      end
    end
  end

  describe "when ADMIN_TOKEN is still the .env.sample default", :admin do
    around do |example|
      with_env("ADMIN_TOKEN" => AdminTokenService::DEFAULT_TOKEN) { example.run }
    end

    it "refuses the default token" do
      post admin_login_path, params: { token: AdminTokenService::DEFAULT_TOKEN }
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("disabled until ADMIN_TOKEN is set")

      get admin_root_path
      expect(response).to redirect_to(admin_login_path)
    end
  end

  describe "when ADMIN_TOKEN is unset", :admin do
    around do |example|
      with_env("ADMIN_TOKEN" => nil) { example.run }
    end

    it "refuses a blank token" do
      post admin_login_path, params: { token: "" }
      expect(response).to have_http_status(:unprocessable_content)

      get admin_root_path
      expect(response).to redirect_to(admin_login_path)
    end
  end

  describe "login throttle" do
    around do |example|
      store = Rack::Attack.cache.store
      Rack::Attack.cache.store = ActiveSupport::Cache::MemoryStore.new
      with_env("ADMIN_TOKEN" => ThirdPartyToolsHelpers::TEST_ADMIN_TOKEN) { example.run }
    ensure
      Rack::Attack.cache.store = store
    end

    it "returns 429 after too many attempts from one IP in a minute" do
      limit = (ENV["THROTTLE_ADMIN_LOGIN_1MIN"].presence || 10).to_i
      limit.times do
        post admin_login_path, params: { token: "wrong" }, headers: { "REMOTE_ADDR" => "203.0.113.9" }
        expect(response).to have_http_status(:unprocessable_content)
      end

      post admin_login_path, params: { token: "wrong" }, headers: { "REMOTE_ADDR" => "203.0.113.9" }
      expect(response).to have_http_status(:too_many_requests)
    end

    admin = Rails.application.config.x.admin_path
    ["/#{admin}/login/", "/#{admin}//login", "/#{admin.upcase}/Login", "/#{admin}/login.json"].each do |variant|
      it "counts #{variant} against the same limit" do
        limit = (ENV["THROTTLE_ADMIN_LOGIN_1MIN"].presence || 10).to_i
        limit.times { post admin_login_path, params: { token: "wrong" }, headers: { "REMOTE_ADDR" => "203.0.113.10" } }

        post variant, params: { token: "wrong" }, headers: { "REMOTE_ADDR" => "203.0.113.10" }
        expect(response).to have_http_status(:too_many_requests)
      end
    end
  end
end
