require "rails_helper"

RSpec.describe "POST /3rd-party-tools (public submission form)", :third_party_tools, type: :request do
  let!(:category) { create(:third_party_tool_category, name: "Sites and tools built on AODP") }
  let(:entry_attrs) do
    {
      third_party_tool_category_id: category.id,
      name: "My Tool",
      url: "https://my-tool.example.com/",
      description: "is a crafting calculator built on AODP prices.",
      submitter_discord: "@my_user"
    }
  end

  around do |example|
    enabled = Rack::Attack.enabled
    Rack::Attack.enabled = false
    example.run
  ensure
    Rack::Attack.enabled = enabled
  end

  before { allow(ThirdPartyToolSubmissionNotificationWorker).to receive(:perform_async) }

  it "shows the form on the page" do
    get third_party_tools_path

    html = Nokogiri::HTML(response.body)
    form = html.at_css("form[action='/3rd-party-tools#submit'][method='post']")
    expect(form).to be_present
    %w[name url third_party_tool_category_id description submitter_discord].each do |field|
      expect(form.at_css("[name='third_party_tool_entry[#{field}]']")).to be_present
    end
    expect(form.at_css("input[name='form_token']")["value"]).to be_present
    expect(form.at_css(".submit-tool__hp input[name='website']")["tabindex"]).to eq("-1")
    expect(form.text).to include("it will be done through Discord, in one of the channels")
  end

  describe "admin link in the Discord notification" do
    it "is built from the request host while Rails checks Host headers" do
      allow(Rails.application.config).to receive(:hosts).and_return([".example.com"])

      post third_party_tool_submissions_path, params: submission_form_params(entry_attrs)

      expect(ThirdPartyToolSubmissionNotificationWorker).to have_received(:perform_async)
        .with(ThirdPartyToolEntry.last.id, "http://www.example.com/#{Rails.application.config.x.admin_path}")
    end

    it "is left out while any Host header is accepted" do
      allow(Rails.application.config).to receive(:hosts).and_return([])

      post third_party_tool_submissions_path, params: submission_form_params(entry_attrs)

      expect(ThirdPartyToolSubmissionNotificationWorker).to have_received(:perform_async).with(ThirdPartyToolEntry.last.id, nil)
    end
  end

  it "saves the submission as pending, not shown on the page, and notifies Discord" do
    expect { post third_party_tool_submissions_path, params: submission_form_params(entry_attrs) }
      .to change(ThirdPartyToolEntry, :count).by(1)

    entry = ThirdPartyToolEntry.last
    expect(entry).to be_pending
    expect(entry).to have_attributes(name: "My Tool", submitter_discord: "my_user", category: category)
    expect(entry.submitted_at).to be_present
    expect(entry.submitter_ip).to be_present
    expect(ThirdPartyToolSubmissionNotificationWorker).to have_received(:perform_async).with(entry.id, anything)

    expect(response).to redirect_to(third_party_tools_path(anchor: "submit"))
    follow_redirect!
    expect(response.body).to include("will appear on this page once an admin has reviewed it")
    expect(Nokogiri::HTML(response.body).css("ul.project-list li").map(&:text)).not_to include(a_string_including("My Tool"))
  end

  it "ignores a status sent with the form" do
    post third_party_tool_submissions_path, params: submission_form_params(entry_attrs.merge(status: "published"))
    expect(ThirdPartyToolEntry.last).to be_pending
  end

  it "re-renders the form with errors and keeps what was typed" do
    post third_party_tool_submissions_path, params: submission_form_params(entry_attrs.merge(description: "", submitter_discord: "bad name"))

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("Description can&#39;t be blank", "Submitter discord is not a valid Discord username")
    expect(response.body).to include('value="My Tool"')
    expect(ThirdPartyToolEntry.count).to eq(0)
    expect(ThirdPartyToolSubmissionNotificationWorker).not_to have_received(:perform_async)
  end

  it "refuses a site that is already listed" do
    create(:third_party_tool_entry, category: category, url: "https://my-tool.example.com")

    post third_party_tool_submissions_path, params: submission_form_params(entry_attrs)

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("Url is already listed or has already been submitted")
  end

  it "silently drops a submission with the honeypot filled in" do
    expect { post third_party_tool_submissions_path, params: submission_form_params(entry_attrs, website: "spam") }
      .not_to change(ThirdPartyToolEntry, :count)

    expect(response).to redirect_to(third_party_tools_path(anchor: "submit"))
    expect(ThirdPartyToolSubmissionNotificationWorker).not_to have_received(:perform_async)
  end

  it "silently drops a submission sent too soon after the form was rendered" do
    expect { post third_party_tool_submissions_path, params: submission_form_params(entry_attrs, rendered_at: Time.current) }
      .not_to change(ThirdPartyToolEntry, :count)

    expect(response).to redirect_to(third_party_tools_path(anchor: "submit"))
  end

  it "asks to try again when the form token is missing" do
    params = submission_form_params(entry_attrs).except(ThirdPartyToolSubmissionFormService::TOKEN_FIELD)

    expect { post third_party_tool_submissions_path, params: params }.not_to change(ThirdPartyToolEntry, :count)

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("The form expired")
    expect(response.body).to include('value="My Tool"')
  end

  describe "rate limit" do
    around do |example|
      store = Rack::Attack.cache.store
      Rack::Attack.cache.store = ActiveSupport::Cache::MemoryStore.new
      Rack::Attack.enabled = true
      example.run
    ensure
      Rack::Attack.cache.store = store
    end

    it "returns 429 after too many submissions from one IP in an hour" do
      limit = (ENV["THROTTLE_TOOL_SUBMISSIONS_1HOUR"].presence || 3).to_i
      limit.times do |i|
        post third_party_tool_submissions_path, params: submission_form_params(entry_attrs.merge(url: "https://t#{i}.example.com/")),
                                                headers: { "REMOTE_ADDR" => "203.0.113.20" }
        expect(response).to have_http_status(:redirect)
      end

      post "/3rd-party-tools/", params: submission_form_params(entry_attrs.merge(url: "https://last.example.com/")),
                                headers: { "REMOTE_ADDR" => "203.0.113.20" }
      expect(response).to have_http_status(:too_many_requests)
    end
  end
end
