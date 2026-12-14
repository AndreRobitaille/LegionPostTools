require "application_system_test_case"

class AiManagementTest < ApplicationSystemTestCase
  test "an administrator reviews a hold, manages the limit and pauses new drafts on a phone" do
    deployed = YAML.safe_load_file(Rails.root.join("config/deploy.yml")).dig("env", "clear")
      .select { |key, _| key.start_with?("OPENAI_ENDEAVOR_", "ENDEAVOR_HISTORY_") }
    previous = ENV.to_h.slice(*deployed.keys)
    ENV.update(deployed)
    org = Organization.create!(name: "Harbor Post 204", unit_type: "american_legion_post", timezone: "America/Chicago")
    Installation.singleton.update!(setup_completed_at: Time.current)
    person = Person.create!(first_name: "Morgan", last_name: "Reed")
    user = User.create!(person:, email_address: "admin@example.com", email_verified_at: Time.current)
    user.permission_grants.create!(capability: "manage_settings")
    settings = AiSetting.create!(organization: org, monthly_limit: 5)
    attrs = { organization: org, purpose: "meeting", model: "gpt-6-astra", reasoning: "high", input_bound: 20_000, output_bound: 20_000 }
    AiAttempt.reserve!(**attrs, workflow: "minutes", stage: "minutes", source_id: 31)
      .record!({ input_tokens: 12_000, output_tokens: 6_000, total_tokens: 18_000 }, status: "succeeded")
    AiAttempt.reserve!(**attrs, workflow: "minutes", stage: "minutes", source_id: 32)
      .record!({}, status: "failed", reason: "timeout")
    AiAttempt.create!(organization: org, workflow: "history", stage: "summary", source_id: 14,
      purpose: "refresh", model: "gpt-6.1-sol", reasoning: "high", period: org.calendar_time_zone.today.beginning_of_month,
      estimated: 1.22, status: "succeeded", total_tokens: 122_000)
    system_sign_in(user)
    visit admin_root_path
    click_link "AI management"
    assert_text "$1.64"
    assert_text "$1.28"
    check_layout("plan-hold")
    click_link "Needs attention (1)"
    assert_text "Run #32"
    assert_no_text "Run #31"
    find("summary", text: "Run #32").click
    check_layout("activity")
    click_link "Settings"
    fill_in "Monthly limit (USD)", with: "3"
    click_button "Save limit"
    assert_text "Monthly limit saved"
    assert_equal 3, settings.reload.monthly_limit
    find("summary", text: "Minutes drafts").click
    select "Pause", from: "minutes_state"
    select "GPT 6.2 Sol", from: "minutes_model"
    check_layout("settings")
    click_button "Save workflow"
    assert_text "Workflow settings saved"
    assert_equal [ "minutes" ], settings.reload.paused
    find("summary", text: "Endeavor history").click
    %w[discovery verify_discovery verify_shared_discovery].each do |stage|
      assert_select "#{stage}_model", selected: "GPT 6.3 Astra · Default"
      assert_select "#{stage}_reasoning", selected: "Medium · Default"
    end
    assert_select "shared_discovery_model", selected: "GPT 6.2 Sol · Default"
    [ 1300, 390, 320 ].each do |width|
      page.current_window.resize_to(width, 1150)
      page.execute_script("document.querySelector('#history_state').closest('details').scrollIntoView()")
      assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")
      capture_system_screenshot("astra-defaults-#{width}")
    end
    click_link "OpenAI key"
    assert_field "New OpenAI API key", with: ""
    check_layout("provider")
    click_link "Spending history"
    assert_text "At least 80%"
    assert_text "$0.08 left"
    click_link "Review calls of $1 or more"
    assert_text "Run #14"
    assert_no_text "Run #32"
  ensure
    deployed&.each_key { |key| ENV[key] = previous[key] }
    page.current_window.resize_to(1400, 1100)
  end

  test "an officer checks upcoming meetings, changes scenarios and traces costs without starting work" do
    previous = ENV["ENDEAVOR_HISTORY_ENABLED"]
    ENV["ENDEAVOR_HISTORY_ENABLED"] = "1"
    travel_to Time.utc(2026, 12, 14, 18)
    org = Organization.create!(name: "Harbor Post 204", unit_type: "american_legion_post", timezone: "America/Chicago")
    Installation.singleton.update!(setup_completed_at: Time.current)
    person = Person.create!(first_name: "Morgan", last_name: "Reed")
    user = User.create!(person:, email_address: "admin@example.com", email_verified_at: Time.current)
    user.permission_grants.create!(capability: "manage_settings")
    settings = AiSetting.create!(organization: org, monthly_limit: 5, meeting_reserve: 2,
      overrides: { "minutes" => { "model" => "gpt-6.2-sol" }, "discovery" => { "model" => "gpt-6-astra" } })
    settings.replace_key!("sk-for-offline-browser")
    settings.save!
    AiModelCheck.create!(organization: org, checked_at: Time.current, listed_at: Time.current, reviewed_at: Time.current,
      review_attempted_at: Time.current, key_stamp: AiModelCheck.stamp(settings.api_key), available: settings.active_models.values + [ "gpt-6.3-astra" ])
    body = org.meeting_bodies.create!(name: "Membership", slug: "membership")
    committee = org.meeting_bodies.create!(name: "Post Executive Committee", slug: "pec")
    [ body, committee ].each_with_index do |group, index|
      create_meeting!(organization: org, meeting_body: group, starts_at: org.calendar_time_zone.local(2026, 12, 17 + 5 * index, 19))
    end
    endeavor = org.endeavors.create!(title: "Scholarship", summary: "Annual awards", created_by: user)
    12.times do |index|
      date = org.calendar_time_zone.local(2026, 12, 5, 19) - index.months
      meeting = create_meeting!(organization: org, meeting_body: index.even? ? body : committee, starts_at: date)
      attrs = { organization: org, period: date.to_date.beginning_of_month, created_at: date,
        model: "gpt-6-astra", status: "succeeded", rates: Ai::Pricing.rates("gpt-6-astra") }
      draft = AiAttempt.new(**attrs, workflow: "minutes", purpose: "meeting", stage: "minutes", source_id: 700 + index, meeting_id: meeting.id)
      draft.assign_usage(input_tokens: 12_000, output_tokens: 6_000 + (index % 5) * 1_000, total_tokens: 18_000 + (index % 5) * 1_000)
      draft.save!
      next if index % 3 == 1
      run = endeavor.history_runs.create!(manifest: { version: 1 }, status: "succeeded", fingerprint: "sample-#{index}")
      search = AiAttempt.new(**attrs, workflow: "history", purpose: "historical", stage: "discovery", project: true, source_id: run.id, task_id: run.id)
      search.assign_usage(input_tokens: 2_000, output_tokens: 4_000 + (index % 4) * 4_000, total_tokens: 6_000 + (index % 4) * 4_000)
      search.save!
    end

    system_sign_in(user)
    assert_no_difference [ "AiAttempt.count", "AiSettingChange.count" ] do
      visit admin_ai_management_path
      assert_text "Scheduled meetings fit"
      assert_text "Post Executive Committee"
      assert_text "GPT 6.3 Astra at medium effort"
      check_layout("plan")
      click_link "Spending history"
      assert_text "Optional searches"
      assert_text "History search"
      check_layout("history")
      click_link "Membership · Dec 5, 2026"
      assert_text "Run #700"
      assert_no_text "Endeavor history · Run"
      click_link "Spending history"
      find(".ai-chart a", text: "Nov 2026").click
      assert_selector "option:checked", text: "November 2026", visible: :all
      click_link "Cost estimator"
      assert_text "This may exceed"
      fill_in "Number of meetings", with: "2"
      click_button "Estimate cost"
      assert_text "The estimate fits"
      select "Routine meeting work", from: "Work to estimate"
      fill_in "Number of meetings", with: "4"
      click_button "Estimate cost"
      assert_text "4 MEETINGS"
      check_layout("estimate")
      select "Search past minutes", from: "Task"
      select "GPT 6.3 Astra", from: "Compare with"
      click_button "Compare costs"
      assert_current_path(/#comparison-cost\z/, url: true)
      assert_text "less at the same usage"
      assert_text "Tested on sample Post meetings at medium effort"
      assert page.evaluate_script("document.querySelector('#comparison-cost').getBoundingClientRect().top < window.innerHeight")
      capture_system_screenshot("ai-compare-320")
      click_link "Plan ahead"
      assert_text "Scheduled meetings fit"
      assert_equal "gpt-6.2-sol", settings.reload.configuration("minutes")["model"]
    end
  ensure
    ENV["ENDEAVOR_HISTORY_ENABLED"] = previous
    page.current_window.resize_to(1400, 1100)
  end

  private

  def check_layout(name)
    [ 1300, 390, 320 ].each do |width|
      page.current_window.resize_to(width, 1250)
      page.execute_script("window.scrollTo(0, 0)")
      assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth"), "#{name} overflows at #{width}"
      assert_empty page.evaluate_script(<<~JS)
        Array.from(document.querySelectorAll(".ai-management :is(button, a, select, input, summary)"))
          .filter(el => el.getClientRects().length && (el.offsetHeight < 44 || parseFloat(getComputedStyle(el).fontSize) < 16))
          .map(el => [el.tagName,el.className,el.offsetHeight])
      JS
      capture_system_screenshot("ai-#{name}-#{width}")
    end
  end
end
