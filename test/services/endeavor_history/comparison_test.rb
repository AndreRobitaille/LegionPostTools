require "test_helper"
require_relative "../../../script/support/endeavor_history_comparison"
require_relative "../../../script/support/endeavor_history_qualification"
require_relative "../../../script/support/endeavor_history_qualification_report"
require_relative "../../support/shared_endeavor_history_provider"

class EndeavorHistoryComparisonTest < ActiveSupport::TestCase
  test "qualification varies the extractor with a fixed independent verifier" do
    snapshot = { "targets" => [ { "id" => 1, "title" => "Car Show", "summary" => "Synthetic case", "guidance" => "", "generation" => 0 } ],
      "catalog" => [], "documents" => [ { "revision_id" => 1, "items" => [ { "key" => "finance", "title" => "Finance report",
        "units" => [ { "id" => "finance:body", "kind" => "body", "text" => "The Car Show received $100." } ] } ] } ] }
    Dir.mktmpdir do |directory|
      ledger = EndeavorHistoryComparison::Ledger.new(path: File.join(directory, "qualification.json"), ceiling: "5")
      provider = SharedEndeavorHistoryTestProvider.new
      config = EndeavorHistory::Config.signature
      EndeavorHistoryComparison::Qualification.new(snapshot: snapshot, ledger: ledger, provider: provider).discovery

      runs = ledger.state.fetch("runs").values
      assert_equal [ "succeeded" ] * 4, runs.pluck("status")
      profiles = runs.pluck("configuration")
      assert_equal %w[gpt-6-astra gpt-6.2-sol gpt-6.2-sol gpt-6.2-astra], profiles.map { |profile| profile.dig("models", "discovery") }
      assert_equal %w[high medium high high], profiles.map { |profile| profile.dig("reasoning", "discovery") }
      assert profiles.all? { |profile| profile.dig("models", "verify_discovery") == "gpt-6-astra" }
      assert_equal config, EndeavorHistory::Config.signature
      assert_equal 0, ledger.charged
    ensure
      ledger&.close
    end
  end

  test "the Astra trial holds sources fixed, tests false alarms and restores profiles with no paid calls" do
    snapshot = JSON.parse(file_fixture("endeavor_history_comparison.json").read)
    Dir.mktmpdir do |directory|
      ledger = EndeavorHistoryComparison::Ledger.new(path: File.join(directory, "offline.json"), ceiling: "1")
      provider = SharedEndeavorHistoryTestProvider.new
      prior = EndeavorHistory::Config.signature
      EndeavorHistoryComparison::Qualification.new(snapshot:, ledger:, provider:).astra_review
      assert_equal prior, EndeavorHistory::Config.signature
      assert_equal 0, ledger.charged
      trials = ledger.state.fetch("runs")
      assert_equal 9, trials.size
      assert_equal "gpt-6.3-astra", trials.fetch("verify_clean/gpt-6.3-astra/high/dec14").dig("configuration", "models", "verify_shared_discovery")
      verifications = provider.calls.select { |stage, _| stage == "verify_shared_discovery" }
      assert_equal 6, verifications.size
      assert_equal 2, verifications.map(&:last).uniq.size
      results = EndeavorHistoryComparison::QualificationReport.build(ledger.state).fetch("trials")
      assert results.all? { |trial| trial["status"] == "succeeded" }, results.inspect
      assert_equal 3, results.count { |trial| trial.dig("reference_checks", "accepted_clean_candidate") }
      assert_equal 3, results.count { |trial| trial.dig("reference_checks", "seeded_units_unflagged")&.size == 3 }
    ensure
      ledger&.close
    end
  end

  test "explicit resume reuses a completed request and leaves a lost request reserved" do
    Dir.mktmpdir do |directory|
      path = File.join(directory, "qualification.json")
      usage = OpenAI::Responses::ResponseUsage.new(input_tokens: 100, output_tokens: 20, total_tokens: 120,
        input_tokens_details: OpenAI::Responses::ResponseUsage::InputTokensDetails.new(cached_tokens: 10, cache_write_tokens: 0))
      response = OpenAI::Responses::Response.new(id: "resp_saved", status: :completed, model: "gpt-6.2-astra", usage: usage,
        output: [ { type: "message", content: [ { type: "output_text", text: '{"endeavors":[]}' } ] } ])
      def response._request_id = "req_saved"
      calls = 0
      transport = Object.new
      transport.define_singleton_method(:create) do |**|
        calls += 1
        raise EndeavorHistory::Error, "timeout" if calls > 1

        response
      end
      request = { model: "gpt-6.2-astra", input: "synthetic", max_output_tokens: 6_000, prompt_cache_options: { mode: :explicit } }
      ledger = EndeavorHistoryComparison::Ledger.new(path: path, ceiling: "5")
      ledger.label = "resume-synthetic"
      ledger.call(transport, request)
      assert_raises(EndeavorHistory::Error) { ledger.call(transport, request.merge(input: "lost")) }
      charged = ledger.charged
      ledger.close

      ledger = EndeavorHistoryComparison::Ledger.new(path: path, ceiling: "5", resume: true)
      ledger.label = "resume-synthetic"
      reused = ledger.call(transport, request)
      assert_equal '{"endeavors":[]}', reused.output_text
      assert_equal "req_saved", reused._request_id
      assert_equal 120, reused.usage.total_tokens
      assert_equal 2, calls
      assert_equal charged, ledger.charged
      assert ledger.state.fetch("steps").last.fetch("reserved")
    ensure
      ledger&.close
    end
  end

  test "qualification supplies structurally valid candidates with hand-seeded semantic defects" do
    cases = EndeavorHistoryComparison::QualificationCases.new(JSON.parse(file_fixture("endeavor_history_comparison.json").read))
    discovery = cases.discovery_verification
    assert_equal discovery.fetch("candidate"), EndeavorHistory::Validate.shared_discovery!(discovery.fetch("candidate"), discovery)
    fake_outreach = discovery.dig("candidate", "endeavors").find { |entry| entry["endeavor_id"] == 8 }
    assert_equal "related", fake_outreach.fetch("items").find { |item| item["key"] == "opening" }.fetch("relevance")
    summary = cases.summary_verification
    assert_equal summary.fetch("candidate"), EndeavorHistory::Validate.summary!(summary.fetch("candidate"), summary.fetch("meetings"),
      account_revision_ids: summary.fetch("account_revision_ids"))
    assert_equal "Roof work approved", summary.dig("candidate", "meetings", 0, "headline", "text")
    assert_includes cases.minutes_input.fetch("numbered_transcript"), "L0005 Chair: The motion was seconded."
    assert_includes cases.long_minutes_input.fetch("numbered_transcript"), "L0369 Robin: I move"
  end

  test "the minutes evaluation ledger excludes transcript text even when incomplete usage is recorded" do
    Dir.mktmpdir do |directory|
      ledger = EndeavorHistoryComparison::Ledger.new(path: File.join(directory, "qualification.json"), ceiling: "5")
      usage = OpenAI::Responses::ResponseUsage.new(input_tokens: 100, output_tokens: 20, total_tokens: 120,
        input_tokens_details: OpenAI::Responses::ResponseUsage::InputTokensDetails.new(cached_tokens: 0, cache_write_tokens: 0))
      response = OpenAI::Responses::Response.new(id: "resp_incomplete", status: :incomplete, model: "gpt-6.2-sol", usage: usage,
        output: [ { type: "message", content: [ { type: "output_text", text: "synthetic partial output" } ] } ])
      def response._request_id = "req_incomplete"
      transport = Object.new
      transport.define_singleton_method(:create) { |**| response }
      ledger.call(transport, model: "gpt-6.2-sol", max_output_tokens: 6_000, prompt_cache_options: { mode: :explicit },
        input: "synthetic transcript marker", text: { format: { name: "minutes_draft_suggestions" } })
      step = ledger.state.fetch("steps").sole
      assert_not step.fetch("reserved")
      assert_equal 120, step.dig("response", :usage).total_tokens
      assert_not_includes ledger.state.to_json, "synthetic transcript marker"
      assert_not_includes ledger.state.to_json, "synthetic partial output"
      assert_equal [], Dir.glob(File.join(directory, "*.minutes-*.json"))
    ensure
      ledger&.close
    end
  end

  test "complete minutes evaluation output can resume from its private artifact" do
    Dir.mktmpdir do |directory|
      path = File.join(directory, "qualification.json")
      complete = '{"suggestions":[{"body":"synthetic complete output"}]}'
      content = OpenAI::Responses::ResponseOutputText.new(type: :output_text, text: complete, annotations: [])
      message = OpenAI::Responses::ResponseOutputMessage.new(type: :message, status: :completed, id: "msg_saved", role: :assistant, content: [ content ])
      response = OpenAI::Responses::Response.new(id: "resp_saved", status: :completed, model: "gpt-6.2-sol", output: [ message ])
      def response._request_id = "req_saved"
      calls = 0
      transport = Object.new
      transport.define_singleton_method(:create) { |**| calls += 1; response }
      request = { model: "gpt-6.2-sol", max_output_tokens: 6_000, prompt_cache_options: { mode: :explicit },
        input: "synthetic transcript marker", text: { format: { name: "minutes_draft_suggestions" } } }
      ledger = EndeavorHistoryComparison::Ledger.new(path: path, ceiling: "5")
      ledger.call(transport, request)
      assert_not_includes ledger.state.to_json, "synthetic complete output"
      artifact = File.join(directory, ledger.state.fetch("steps").sole.fetch("output_artifact"))
      assert_equal 0600, File.stat(artifact).mode & 0777
      ledger.close

      ledger = EndeavorHistoryComparison::Ledger.new(path: path, ceiling: "5", resume: true)
      assert_equal complete, ledger.call(transport, request).output_text
      assert_equal 1, calls
    ensure
      ledger&.close
    end
  end

  test "comparison uses production stages without reading or writing the database" do
    source = { "revision_id" => 1, "sha256" => "synthetic", "items" => [
      { "key" => "one", "title" => "Finance report", "units" => [ { "id" => "one:body", "kind" => "body", "text" => "Both events received $100." } ] }
    ] }
    targets = %w[Car\ Show Picnic].each_with_index.map do |title, i|
      { "id" => i + 1, "title" => title, "summary" => "Synthetic", "guidance" => "", "generation" => 0 }
    end
    snapshot = { "targets" => targets, "catalog" => targets, "documents" => [ source ] }
    provider = SharedEndeavorHistoryTestProvider.new
    shared = {}
    sql = []
    callback = ->(*args) { sql << args.last[:sql] }
    results = ActiveSupport::Notifications.subscribed(callback, "sql.active_record") do
      targets.map { |target| EndeavorHistoryComparison::Pipeline.new(snapshot: snapshot, target: target, provider: provider, shared: shared).call }
    end
    assert_empty sql
    assert_equal %w[shared_discovery verify_shared_discovery summary verify_summary summary verify_summary], provider.calls.map(&:first)
    assert results.all? { |result| result["evidence"].first["facts"].first["text"].include?("$100") }
  end

  test "budget is durable before dispatch and unknown failure cannot release it or change ceiling" do
    Dir.mktmpdir do |directory|
      path = File.join(directory, "ledger.json")
      ledger = EndeavorHistoryComparison::Ledger.new(path: path, ceiling: "1.3")
      params = { model: "gpt-6-astra", input: "synthetic", max_output_tokens: 24_000, prompt_cache_options: { mode: :explicit } }
      calls = 0
      transport = Object.new
      transport.define_singleton_method(:create) do |**_params|
        calls += 1
        raise "Reservation not saved" unless JSON.parse(File.read(path))["steps"].first["reserved"]
        raise EndeavorHistory::Error, "timeout"
      end
      assert_raises(EndeavorHistory::Error) { ledger.call(transport, params) }
      assert ledger.state["steps"].first["reserved"]
      assert_operator ledger.charged, :>, 1.2
      ledger.close
      ledger = EndeavorHistoryComparison::Ledger.new(path: path, ceiling: "1.3")
      assert_equal "evaluation_budget", assert_raises(EndeavorHistory::Error) { ledger.call(transport, params) }.category
      assert_equal 1, calls
      assert_equal 0600, File.stat(path).mode & 0777
      ledger.close
      assert_raises(RuntimeError) { EndeavorHistoryComparison::Ledger.new(path: path, ceiling: "2") }
    ensure
      ledger&.close
    end
  end

  test "a larger target and item matrix splits whole items and shares every batch" do
    snapshot = JSON.parse(file_fixture("endeavor_history_comparison.json").read)
    snapshot["targets"][0]["title"] = "Car Show"
    items = 35.times.map do |index|
      { "key" => "item-#{index}", "title" => "Unrelated report", "units" => [ { "id" => "unit-#{index}", "kind" => "body", "text" => "Procedural business." } ] }
    end
    snapshot["documents"][0]["items"] = items
    provider = SharedEndeavorHistoryTestProvider.new
    shared = {}
    snapshot["targets"].each do |target|
      result = EndeavorHistoryComparison::Pipeline.new(snapshot: snapshot, target: target, provider: provider, shared: shared).call
      assert_empty result["meetings"]
      assert_equal items.pluck("key"), result["evidence"].first["coverage"].pluck("key")
    end
    extractions = provider.calls.select { |stage, _input| stage == "shared_discovery" }
    assert_equal 4, extractions.size
    assert_equal 8, provider.calls.size
    assert_equal items, extractions.flat_map { |_stage, input| input["source"]["items"] }
    assert extractions.all? { |_stage, input| input["endeavors"].size * input["source"]["items"].size <= 120 }
  end

  test "incomplete provider responses still record their measured usage and standard service tier" do
    Dir.mktmpdir do |directory|
      ledger = EndeavorHistoryComparison::Ledger.new(path: File.join(directory, "ledger.json"), ceiling: "2")
      response = OpenAI::Models::Responses::Response.new(id: "resp_synthetic", status: :incomplete,
        usage: OpenAI::Models::Responses::ResponseUsage.new(input_tokens: 100, output_tokens: 20, total_tokens: 120,
          input_tokens_details: OpenAI::Models::Responses::ResponseUsage::InputTokensDetails.new(cached_tokens: 10, cache_write_tokens: 0)))
      def response._request_id = "req_synthetic"
      transport = Object.new
      received = nil
      transport.define_singleton_method(:create) { |**params| received = params; response }
      ledger.call(transport, model: "gpt-6-astra", input: "synthetic", max_output_tokens: 24_000, prompt_cache_options: { mode: :explicit })
      assert_equal :default, received[:service_tier]
      assert_not ledger.state["steps"].first["reserved"]
      assert_equal BigDecimal("0.00191"), ledger.charged
    ensure
      ledger&.close
    end
  end

  test "an output cap too small for one shared item refuses before spending" do
    previous = ENV["ENDEAVOR_HISTORY_MAX_OUTPUT_TOKENS"]
    ENV["ENDEAVOR_HISTORY_MAX_OUTPUT_TOKENS"] = "2000"
    snapshot = JSON.parse(file_fixture("endeavor_history_comparison.json").read)
    provider = SharedEndeavorHistoryTestProvider.new
    error = assert_raises(EndeavorHistory::Error) do
      EndeavorHistoryComparison::Pipeline.new(snapshot: snapshot, target: snapshot["targets"].first, provider: provider, shared: {}).call
    end
    assert_equal "input_limit", error.category
    assert_empty provider.calls
  ensure
    ENV["ENDEAVOR_HISTORY_MAX_OUTPUT_TOKENS"] = previous
  end

  test "another annual event's dated heading does not force its date into a cross-reference" do
    item = { "key" => "annual", "primary_endeavor_id" => 2, "units" => [
      { "id" => "title", "kind" => "title", "text" => "2027 Car Show: August 14, 2027" },
      { "id" => "body", "kind" => "body", "text" => "The completed 2026 show is a separate annual event." }
    ] }
    data = { "items" => [ { "key" => "annual", "relevance" => "related", "reason" => "Explicit distinction.",
      "facts" => [ { "text" => "The completed 2026 show is a separate annual event.", "kind" => "report", "source_ids" => [ "body" ] } ], "outcomes" => [] } ] }
    source = { "items" => [ item ], "target_endeavor_id" => 1 }
    assert_equal data, EndeavorHistory::Validate.discovery!(data, source)
    assert_raises(EndeavorHistory::Error) { EndeavorHistory::Validate.discovery!(data, source.merge("target_endeavor_id" => 2)) }
    item["primary_endeavor_id"] = nil
    assert_raises(EndeavorHistory::Error) { EndeavorHistory::Validate.discovery!(data, source) }
  end
end
