require "test_helper"

class Admin::AiManagementControllerTest < ActionDispatch::IntegrationTest
  setup do
    @org = Organization.create!(name: "Harbor Post", unit_type: "american_legion_post", timezone: "America/Chicago")
    Installation.singleton.update!(setup_completed_at: Time.current)
    @user = User.create!(person: Person.create!(first_name: "Morgan", last_name: "Reed"), email_address: "admin@example.com")
    @grant = @user.permission_grants.create!(capability: "manage_settings")
    @session_record = sign_in_as(@user)
  end

  test "admin pages do not contact the provider or persist defaults and officer access cannot read or write" do
    with_stubbed_class_method(OpenAI::Client, :new, ->(**) { flunk "Unexpected external call" }) do
      assert_no_difference [ "AiAttempt.count", "AiSetting.count", "AiSettingChange.count" ] do
        %w[plan estimate usage activity settings provider].each do |tab|
          get admin_ai_management_path(tab:)
          assert_response :success
          assert_includes response.headers["Cache-Control"], "no-store"
          assert_select "h1", "AI management"
        end
        @user.permission_grants.create!(capability: "manage_minutes")
        @grant.destroy!
        get admin_ai_management_path
        assert_redirected_to root_path
        patch limit_admin_ai_management_path, params: { version: -1, monthly_limit: "22.00" }
        assert_redirected_to root_path
        post check_admin_ai_management_path
        assert_redirected_to root_path
        patch credential_admin_ai_management_path, params: { version: -1, operation: "replace", api_key: "synthetic-key" }
        assert_redirected_to root_path
      end
    end
  end

  test "settings persist with an audit trail and reject stale versions and invalid amounts or choices" do
    patch limit_admin_ai_management_path, params: { version: -1, monthly_limit: "10.25" }
    follow_redirect!
    assert_select "input[name=monthly_limit][value='10.25']"
    assert_equal @user, AiSettingChange.sole.actor
    patch limit_admin_ai_management_path, params: { version: -1, monthly_limit: "" }
    assert_match(/Another administrator/, flash[:alert])
    assert_no_difference "AiSettingChange.count" do
      %w[-1 0.001 NaN 10xyz 1e3].each do |value|
        patch limit_admin_ai_management_path, params: { version: 0, monthly_limit: value }
        assert_match(/nonnegative/, flash[:alert])
      end
      patch workflow_admin_ai_management_path, params: workflow_params("unknown-model")
      assert_match(/supported/, flash[:alert])
    end
    patch workflow_admin_ai_management_path, params: workflow_params("gpt-6.2-sol")
    assert_equal [ "minutes" ], AiSetting.sole.paused
    assert_equal "medium", AiSetting.sole.configuration("minutes")["reasoning"]
    get admin_ai_management_path(tab: "settings")
    assert_select "select#minutes_model option[selected]", "GPT 6.2 Sol"
    assert_equal 10.25.to_d, AiSetting.sole.monthly_limit
  end

  test "a checked encrypted replacement is write only and removal restores the deployment source" do
    key = "sk-synthetic-replacement"
    with_stubbed_class_method(AiSetting, :deployment_key, -> { "sk-synthetic-deployment" }) do
      with_stubbed_class_method(Ai::Connection, :models, ->(value) { [ "gpt-6-astra" ] if value == key }) do
        patch credential_admin_ai_management_path, params: { version: -1, operation: "replace", api_key: key }
        assert_equal key, AiSetting.sole.api_key
        assert_not_includes AiSetting.sole.attributes.to_json, key
        assert_not_includes AiSettingChange.sole.attributes.to_json, key
        assert_equal "[FILTERED]", request.filtered_parameters["api_key"]
        follow_redirect!
        assert_includes response.body, "Encrypted Post key"
        assert_not_includes response.body, key
        assert_not_includes response.body, "sk-synthetic-deployment"
        post check_admin_ai_management_path
        assert_match(/accepted/, flash[:notice])
        patch credential_admin_ai_management_path, params: { version: 0, operation: "replace", api_key: "sk-synthetic-wrong" }
        assert_match(/could not verify/, flash[:alert])
        assert_equal key, AiSetting.sole.api_key
        patch credential_admin_ai_management_path, params: { version: 0, operation: "remove" }
        assert_equal "sk-synthetic-deployment", AiSetting.sole.api_key
      end
    end
  end

  test "the SDK checks the replacement via the model list and never generates content or echoes provider errors" do
    requests = []
    transport = Object.new
    transport.define_singleton_method(:execute) do |request|
      requests << request
      success = requests.size == 1
      body = success ? { object: "list", data: [] } : { error: { message: "REJECTED_KEY_CANARY" } }
      OpenAI::HTTPClient::Response.new(status: success ? 200 : 401, headers: { "content-type" => "application/json" },
        body: [ body.to_json ].each)
    end
    constructor = OpenAI::Client.method(:new)
    with_stubbed_class_method(OpenAI::Client, :new, ->(**options) { constructor.call(**options, http_client: transport) }) do
      patch credential_admin_ai_management_path, params: { version: -1, operation: "replace", api_key: "sk-offline-success" }
      assert_equal "sk-offline-success", AiSetting.sole.api_key
      patch credential_admin_ai_management_path, params: { version: 0, operation: "replace", api_key: "sk-offline-rejected" }
      follow_redirect!
      assert_includes response.body, "could not verify"
      assert_not_includes response.body, "REJECTED_KEY_CANARY"
      assert_equal "sk-offline-success", AiSetting.sole.api_key
      assert_equal %i[get get], requests.map(&:method)
      assert_equal [ "https://api.openai.com/v1/models" ], requests.map { |request| request.url.to_s }.uniq
      assert_empty AiAttempt.all
    end
  end

  test "revocation while a key is being checked prevents replacement" do
    grant = @grant
    with_stubbed_class_method(Ai::Connection, :models, ->(*) { grant.destroy!; [] }) do
      patch credential_admin_ai_management_path, params: { operation: "replace", version: -1, api_key: "sk-not-saved" }
      assert_redirected_to admin_ai_management_path(tab: "provider")
      assert_empty AiSetting.all
      assert_empty AiSettingChange.all
    end
  end

  test "expired identity requires fresh confirmation and never stores or replays a pending key" do
    @session_record.update!(authenticated_at: 1.hour.ago)
    with_stubbed_class_method(Ai::Connection, :models, ->(*) { flunk "Should not contact provider" }) do
      patch credential_admin_ai_management_path, params: { operation: "replace", version: -1, api_key: "sk-never-replay" }
      follow_redirect!
      assert_select "input[name=api_key]", count: 0
      assert_not_includes response.body, "sk-never-replay"
      perform_enqueued_jobs { post agent_access_reauthentication_path(kind: "ai") }
      follow_redirect!
      assert_select "input[name=code]"
      code = ActionMailer::Base.deliveries.last.text_part.body.to_s[/\b\d{4} \d{4}\b/]
      post verify_agent_access_reauthentication_path(kind: "ai"), params: { code: }
      follow_redirect!
      assert_select "input[name=api_key][type=password]"
      assert_empty AiSetting.all
    end
  end

  test "amounts are scoped to this Post and month and checked charges replace uncertain holds once" do
    attempt = AiAttempt.reserve!(organization: @org, workflow: "minutes", stage: "minutes", source_id: 33,
      purpose: "meeting", model: "gpt-6-astra", input_bound: 100, output_bound: 20_000)
    attempt.record!({}, status: "failed", reason: "timeout")
    other = attempt.dup
    other.organization = Organization.create!(name: "Elsewhere", unit_type: "american_legion_post", timezone: "UTC")
    other.update!(source_id: 34)
    get admin_ai_management_path(tab: "activity", filter: "attention")
    assert_includes response.body, "Run #33"
    assert_not_includes response.body, "Run #34"
    patch reconcile_admin_ai_management_path, params: { attempt_id: other.id, amount: "1", version: other.updated_at.iso8601(6) }
    assert_response :not_found
    version = attempt.updated_at.iso8601(6)
    patch reconcile_admin_ai_management_path, params: { attempt_id: attempt.id, amount: "1.45", version: }
    patch reconcile_admin_ai_management_path, params: { attempt_id: attempt.id, amount: "0", version: }
    assert_match(/latest charge/, flash[:alert])
    get admin_ai_management_path
    assert_includes response.body, "$1.45"
    assert_equal 1.45.to_d, attempt.reload.confirmed
    assert_nil attempt.held
    assert_equal "reconciliation", AiSettingChange.sole.action
  end

  test "protected amount and handoff use the current settings version and this Post's offices" do
    office = @org.position_titles.create!(name: "Finance Officer")
    other = Organization.create!(name: "Elsewhere", unit_type: "american_legion_post", timezone: "UTC")
    foreign = other.position_titles.create!(name: "Commander")
    patch limit_admin_ai_management_path, params: { version: -1, monthly_limit: "2", meeting_reserve: "3" }
    assert_empty AiSetting.all
    patch limit_admin_ai_management_path, params: { version: -1, monthly_limit: "5", meeting_reserve: "3" }
    assert_equal 3, AiSetting.sole.meeting_reserve
    patch offices_admin_ai_management_path, params: { version: 0, access_office_id: foreign.id, billing_office_id: office.id }
    assert_nil AiSetting.sole.billing_office_id
    patch offices_admin_ai_management_path, params: { version: 0, access_office_id: "", billing_office_id: office.id }
    follow_redirect!
    assert_select "#billing_office_id option[selected]", "Finance Officer"
    assert_equal "offices", AiSettingChange.last.action
    patch limit_admin_ai_management_path, params: { version: 0, monthly_limit: "4", meeting_reserve: "0" }
    assert_equal 3, AiSetting.sole.meeting_reserve
    patch workflow_admin_ai_management_path, params: workflow_params("gpt-6.3-astra").merge(version: 1)
    assert_match(/supported/, flash[:alert])
    @grant.destroy!
    patch offices_admin_ai_management_path, params: { version: 1, access_office_id: "", billing_office_id: "" }
    assert_redirected_to root_path
    assert_equal office.id, AiSetting.sole.billing_office_id
  end

  test "history defaults, manual selections and restoring defaults agree across requests" do
    stages = %w[discovery verify_discovery verify_shared_discovery]
    get admin_ai_management_path(tab: "settings")
    stages.each do |stage|
      assert_select "##{stage}_model option[selected][value='']", "GPT 6.3 Astra · Default"
      assert_select "##{stage}_reasoning option[selected][value='']", "Medium · Default"
      assert_select "##{stage}_model option[value='gpt-6.3-astra']", "GPT 6.3 Astra"
    end
    assert_select "#summary_model option[value='gpt-6.3-astra']", count: 0
    choices = AiSetting.new.stages("history").keys.index_with { { model: "", reasoning: "" } }
    params = { workflow: "history", state: "on", choices: choices }
    original = EndeavorHistory::Prompt.policy_digest("discovery")
    choices["discovery"] = { model: "gpt-6-astra", reasoning: "high" }
    choices["verify_discovery"] = { model: "gpt-6.3-astra", reasoning: "low" }
    choices["summary"] = { model: "gpt-6.2-sol", reasoning: "high" }
    assert_no_difference "AiAttempt.count" do
      patch workflow_admin_ai_management_path, params: params.merge(version: -1)
      follow_redirect!
      assert_select "#discovery_model option[selected]", "GPT 6 Astra"
      assert_select "#verify_discovery_reasoning option[selected]", "Low"
      assert_equal "gpt-6-astra", EndeavorHistory::Config.model("discovery")
      assert_not_equal original, EndeavorHistory::Prompt.policy_digest("discovery")
      assert_equal EndeavorHistory::Prompt::COMMON + EndeavorHistory::Prompt::DISCOVERY, EndeavorHistory::Prompt.instructions("discovery")

      stages.each { |stage| choices[stage] = { model: "", reasoning: "" } }
      patch workflow_admin_ai_management_path, params: params.merge(version: AiSetting.sole.version)
      follow_redirect!
      assert_equal [ "summary" ], AiSetting.sole.overrides.keys
      assert_equal original, EndeavorHistory::Prompt.policy_digest("discovery")
      assert_equal "gpt-6.2-sol", EndeavorHistory::Config.model("summary")
      stages.each do |stage|
        assert_select "##{stage}_model option[selected]", "GPT 6.3 Astra · Default"
        assert_equal %w[gpt-6.3-astra medium], AiSetting.sole.configuration(stage).values_at("model", "reasoning")
      end
    end
    assert_equal 2, AiSettingChange.count
  end

  test "a weekly check retains only public model metadata and never treats a failed list as a removal" do
    key = "sk-synthetic-connection"
    response = %w[gpt-6.3-astra gpt-7-sol ft:private-do-not-save]
    with_stubbed_class_method(AiSetting, :deployment_key, -> { key }) do
      with_stubbed_class_method(Ai::Connection, :models, ->(value) { raise "wrong connection" unless key == value; response }) do
        review = { price_changes: [ "gpt-6-astra" ], retirements: { "gpt-6-astra" => "2027-02-15" } }
        with_stubbed_class_method(Ai::CatalogReview, :call, -> { review }) do
          assert_no_difference [ "AiAttempt.count", "AiSettingChange.count" ] do
            AiModelCheckJob.perform_now
            snapshot = AiModelCheck.sole
            assert_not_includes snapshot.attributes.to_json, key
            assert_not_includes snapshot.attributes.to_json, "private-do-not-save"
            assert_equal :listed, snapshot.connection_status(key)
            assert_equal [ "gpt-7-sol" ], snapshot.new_families
            assert_equal :unchecked, snapshot.connection_status("sk-another-connection")
            get admin_ai_management_path(tab: "provider")
            assert_includes response_body = @response.body, "Not listed"
            assert_includes response_body, "2027-02-15"
            assert_includes response_body, "Published rates may have changed"
            response = review = nil
            travel 1.day do
              AiModelCheckJob.perform_now
              assert_equal :failed, snapshot.reload.connection_status(key)
              assert_predicate snapshot, :review_stale?
              get admin_ai_management_path(tab: "provider")
              assert_includes @response.body, "last connection check failed"
              assert_not_includes @response.body, "Not listed"
            end
          end
        end
      end
    end
  end

  test "price and retirement review is advisory and distinguishes replacements from retiring models" do
    source = <<~TEXT
      ### Standard pricing data
      | Model | Short context input | Short context output | Short context cached input | Short context 30m write | Short context 12h write | Long context input | Long context output | Long context cached input | Long context 30m write | Long context 12h write |
      | --- |
      | gpt-6-astra | $10.00 | $50.00 | $1.00 | $12.50 | $25.00 | $20.00 | $75.00 | $2.00 | $25.00 | $50.00 |
      | gpt-6.3-astra | $8.00 | $42.00 | $0.40 | $10.00 | $20.00 | $16.00 | $60.00 | $0.80 | $20.00 | $40.00 |
    TEXT
    notices = "| Shutdown date | Affected model | Replacement |\n| **Jan 6, 2027** | `gpt-6-astra` | `gpt-6.3-astra` |"
    review = Ai::CatalogReview.new.review(source, notices)
    assert_equal({ "gpt-6-astra" => "2027-01-06" }, review.fetch(:retirements))
    assert_includes review.fetch(:price_changes), "gpt-6.3-astra"
    assert_not_includes review.fetch(:price_changes), "gpt-6-astra"
    assert_equal "40", Ai::Pricing.rates("gpt-6.3-astra").fetch("output")
    assert_nil Ai::CatalogReview.new.review("unrecognized", notices)
    assert_nil Ai::CatalogReview.new.review(source, "invalid")
  end

  private

  def workflow_params(model)
    { workflow: "minutes", state: "paused", version: 0, choices: { minutes: { model:, reasoning: "medium" } } }
  end
end
