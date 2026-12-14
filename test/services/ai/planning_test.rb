require "test_helper"

class Ai::PlanningTest < ActiveSupport::TestCase
  setup do
    travel_to Time.utc(2026, 12, 14, 18)
    @old_history = ENV["ENDEAVOR_HISTORY_ENABLED"]
    ENV["ENDEAVOR_HISTORY_ENABLED"] = "1"
    @org = Organization.create!(name: "Harbor Post", unit_type: "american_legion_post", timezone: "America/Chicago")
    @body = @org.meeting_bodies.create!(name: "Membership", slug: "membership")
    @settings = AiSetting.create!(organization: @org, monthly_limit: 5, meeting_reserve: 2,
      overrides: { minutes: { model: "gpt-6-astra", reasoning: "high" }, discovery: { model: "gpt-6-astra" } })
    @report = Ai::Report.new(@org, nil)
    @sequence = 100
  end

  teardown do
    ENV["ENDEAVOR_HISTORY_ENABLED"] = @old_history
  end

  test "the calendar uses the Post month, matching bodies and complete meetings, with retries counted once" do
    other = @org.meeting_bodies.create!(name: "Executive", slug: "exec")
    oct = meeting(2.months.ago)
    add(oct, input: 100_000, status: "failed")
    add(oct, input: 30_000, purpose: "retry")
    add(meeting(1.month.ago), input: 20_000)
    add(meeting(3.months.ago, other), input: 500_000)
    add(meeting(2.weeks.ago), input: nil)
    add(meeting(5.days.ago), input: 20_000, status: "failed")
    add(meeting(Time.current), input: 100, status: "pending")
    visit = meeting(Time.utc(2027, 1, 1, 5, 59))
    next_month = meeting(Time.utc(2027, 1, 1, 6))
    forecast = Ai::Forecast.new(@settings, @report)
    assert_equal visit, forecast.upcoming.sole.meeting
    assert_equal next_month, forecast.next_meeting.meeting
    assert_equal Ai::Forecast::Quote.new(0.2.to_d, 1.3.to_d, 2), forecast.upcoming.sole.quote
    assert_equal 3, forecast.annual.count
    assert_nil forecast.month_end
    assert_nil forecast.project_room
    @settings.update!(paused: [ "minutes" ])
    assert_nil Ai::Forecast.new(@settings, @report).upcoming.sole.quote
  end

  test "a cross-month job reports each month's charge and full cost without multiplying shared checks" do
    prior = meeting(1.month.ago)
    add(prior, input: 30_000, date: 1.month.ago, status: "failed")
    add(prior, input: 20_000, purpose: "retry")
    add(prior, input: 20_000, stage: "verify_shared_discovery", workflow: "history")
    report = Ai::Spending.new(@org, @report)
    assert_equal 12, report.months.size
    assert_equal 0, report.months[2].calls
    assert_equal [ 0.4.to_d, 0.3.to_d ], report.months.first(2).map(&:routine)
    job = report.work.sole
    assert_equal prior, job.meeting
    assert_equal 3, job.count
    assert_equal 0.4.to_d, job.month
    assert_equal 0.7.to_d, job.whole
    assert_equal 1, job.retries
  end

  test "comparison pairs only the last 90 local days, honors cache and does not reprice historic evidence" do
    add(nil, date: (Date.new(2026, 12, 14) - 90).in_time_zone(@report.zone).end_of_day)
    recent = add(nil, date: (Date.new(2026, 12, 14) - 89).in_time_zone(@report.zone), input: 12_000, output: 6_000)
    add(nil, input: nil, status: "failed")
    recent.update!(confirmed: 0.99)
    forecast = Ai::Forecast.new(@settings, @report)
    compare = forecast.compare("minutes", "gpt-6.3-astra")
    assert_equal [ 1, 1 ], [ compare.included, compare.missing ]
    assert_equal 0.42.to_d, compare.baseline
    assert_equal 0.336.to_d, compare.alternative
    assert_equal 0.99.to_d, recent.reload.expense
    recent.update!(cached_input_tokens: 10_000)
    assert_equal 0.26.to_d, Ai::Pricing.reprice(recent, "gpt-6.3-astra")
  end

  test "optional project costs include repairs across runs, protect the floor and leave routine calls available" do
    user = User.create!(person: Person.create!(first_name: "Morgan", last_name: "Reed"), email_address: "admin@example.com")
    endeavor = @org.endeavors.create!(title: "Scholarship", summary: "Awards", created_by: user)
    2.times do |index|
      run = endeavor.history_runs.create!(manifest: { version: 1 }, status: "succeeded", fingerprint: "project-#{index}")
      common = { workflow: "history", project: true, source_id: run.id, task_id: run.id, stage: "discovery" }
      add(nil, **common, input: 100_000)
      add(nil, **common, input: 10_000, purpose: "repair", sequence: 1)
    end
    forecast = Ai::Forecast.new(@settings, @report)
    assert_equal 0.8.to_d, forecast.project_room
    assert_equal 3.3.to_d, forecast.project_quote.times(3).high
    assert_equal 2.2.to_d, Ai::Spending.new(@org, @report).months.first.projects
    assert_nil forecast.meeting_quote
    options = { organization: @org, input_bound: 100, output_bound: 20_000, model: "gpt-6-astra" }
    project = AiAttempt.reserve!(**options, workflow: "history", source_id: 988, project: true, purpose: "repair", stage: "verify_discovery")
    assert_equal "meeting_reserve", project.reason
    assert_nil project.reservation
    draft = AiAttempt.reserve!(**options, workflow: "minutes", source_id: 989, purpose: "meeting", stage: "minutes")
    assert_equal "pending", draft.status
    assert_equal "pending", AiAttempt.reserve!(**options, workflow: "history", source_id: 990, stage: "summary", purpose: "attestation").status
  end

  test "recommendations require current access, reviewed pricing, relevant evidence and a paired savings estimate" do
    add(nil)
    add(nil, workflow: "history", stage: "discovery")
    forecast = Ai::Forecast.new(@settings, @report)
    check = AiModelCheck.new(available: %w[gpt-6-astra gpt-6.2-sol gpt-6.3-astra], reviewed_at: Time.current, review_attempted_at: Time.current)
    advice = Ai::Recommendations.new(@settings, forecast, check, :listed)
    assert_equal "gpt-6.2-sol", advice.saving.model
    assert_nil Ai::Recommendations.new(@settings, forecast, check, :failed).saving
    check.retirements = { "gpt-6.2-sol" => "2027-01-05" }
    assert_equal "gpt-6.3-astra", advice.saving.model
    assert_equal "discovery", advice.saving.stage
    check.price_changes = [ "gpt-6.3-astra" ]
    assert_nil advice.saving
    check.retirements = {}
    travel 9.days
    assert_nil advice.saving
  end

  private

  def meeting(at, body = @body)
    create_meeting!(organization: @org, meeting_body: body, starts_at: at)
  end

  def add(meeting, input: 10_000, output: 0, date: 1.hour.ago, **options)
    @sequence += 1
    defaults = { organization: @org, created_at: date, period: date.in_time_zone(@report.zone).to_date.beginning_of_month,
      meeting_id: meeting&.id, model: "gpt-6-astra", rates: Ai::Pricing.rates("gpt-6-astra"),
      status: "succeeded", workflow: "minutes", source_id: @sequence, purpose: "meeting", stage: "minutes" }
    AiAttempt.create!(defaults.merge(options)) { |attempt| attempt.assign_usage(input_tokens: input, output_tokens: output) }
  end
end
