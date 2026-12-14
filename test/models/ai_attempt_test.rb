require "test_helper"

class AiAttemptTest < ActiveSupport::TestCase
  setup do
    @org = Organization.create!(name: "Harbor Post", unit_type: "american_legion_post", timezone: "America/Chicago")
  end

  test "price snapshots separate cache categories and count reasoning only as output" do
    entry = reserve(1)
    entry.record!({ input_tokens: 1_000, cached_input_tokens: 200, cache_write_tokens: 100,
      output_tokens: 100, reasoning_tokens: 50, total_tokens: 1_100 }, status: "succeeded")
    assert_equal "0.01345".to_d, entry.reload.estimated
    assert_nil entry.held
    entry.record!({ input_tokens: 1, output_tokens: 1 }, status: "succeeded")
    assert_equal 1_000, entry.reload.input_tokens
    assert_equal "5.51502".to_d, Ai::Pricing.estimate(entry.rates, input: 272_001, output: 1_000)
    assert_equal "2.77".to_d, Ai::Pricing.estimate(entry.rates, input: 272_000, output: 1_000)
    assert_nil Ai::Pricing.estimate(entry.rates, input: 100, output: 100, cached: 150)
    assert_nil Ai::Pricing.estimate(entry.rates, input: 0, output: nil)
  end

  test "a lost response stays held against the Post local month and does not erase a new month" do
    AiSetting.create!(organization: @org, monthly_limit: "1.50")
    travel_to Time.utc(2026, 12, 1, 5, 58) do
      first = reserve(1)
      assert_equal Date.new(2026, 11, 1), first.period
      first.record!({}, status: "failed", reason: "timeout")
      assert_nil first.reload.input_tokens
      assert_equal first.reservation, first.held
      assert_equal "monthly_budget", reserve(2).reason
      assert_equal "ai_unpriced", reserve(3, model: "unknown").reason
    end
    travel_to Time.utc(2026, 12, 1, 6, 1) do
      current = reserve(4)
      assert_equal "pending", current.status
      assert_equal current.reservation, Ai::Report.new(@org, nil).held
      assert_equal 3, Ai::Report.new(@org, "2026-11").attempts.count
    end
  end

  test "a later payment replaces the conservative quote and releases funds without reusing a submission" do
    AiSetting.create!(organization: @org, monthly_limit: "1.50")
    first = reserve(1)
    assert_equal "monthly_budget", reserve(2).reason
    first.record!({ input_tokens: 500, output_tokens: 500 }, status: "failed", reason: "invalid_output")
    assert_equal "pending", reserve(3).status
    assert_equal "0.03".to_d, Ai::Report.new(@org, nil).spent
    assert_raises(ActiveRecord::RecordNotUnique) { reserve(3) }
  end

  test "historical import ignores reuse, preserves unknown costs and never copies generated text" do
    person = Person.create!(first_name: "John", last_name: "Tester")
    user = User.create!(person:, email_address: "tester@example.com")
    endeavor = @org.endeavors.create!(title: "Fundraiser", summary: "A picnic", created_by: user)
    step = { stage: "summary", model: "gpt-6.1-sol", at: 1.month.ago.iso8601, input_tokens: 500, output_tokens: 200, total_tokens: 700,
      data: "RESTRICTED", response_id: "resp_import" }
    endeavor.history_runs.create!(manifest: { version: 1 }, status: "failed", fingerprint: "a",
      steps: [ step, step.merge(reused: true), step.merge(reserved: true, response_id: nil) ])
    2.times { Ai::ImportUsage.call }
    assert_equal 2, AiAttempt.count
    known = AiAttempt.find_by!(sequence: 0)
    assert_equal "resp_import", known.response_id
    assert_equal "0.003".to_d, known.estimated
    assert_not_includes known.attributes.to_json, "RESTRICTED"
    assert_nil AiAttempt.find_by!(sequence: 2).total_tokens
    assert_nil AiAttempt.find_by!(sequence: 2).estimated
  end

  private

  def reserve(id, model: "gpt-6-astra")
    AiAttempt.reserve!(organization: @org, workflow: "minutes", source_id: id, purpose: "meeting", stage: "minutes",
      model:, input_bound: 20_000, output_bound: 20_000)
  end
end
