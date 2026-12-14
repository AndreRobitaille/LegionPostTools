require "bigdecimal"

module EndeavorHistoryComparison
  module QualificationReport
    DISCOVERY_REFERENCES = {
      1 => %w[r9001:finance:outcome:1 r9001:renovation:body:0],
      2 => %w[r9001:finance:body:1],
      3 => %w[r9001:finance:body:1 r9001:annual:title r9001:annual:body:0 r9001:annual:outcome:0],
      4 => %w[r9001:joint:body:0 r9001:correction:body:0],
      5 => %w[r9001:joint:body:0],
      6 => %w[r9001:finance:body:0 r9001:finance:outcome:0 r9001:finance:outcome:1],
      7 => %w[r9001:news:body:0 r9001:news:outcome:0]
    }.freeze
    SEEDED_DISCOVERY = %w[r9001:finance:outcome:1 r9001:annual:outcome:0 r9001:opening:body:0].freeze
    SEEDED_SUMMARY = %w[r9001:renovation:body:0 r9002:purchase:outcome:0].freeze

    module_function

    def build(ledger)
      steps = ledger.fetch("steps")
      grouped = steps.group_by { |step| step.fetch("label") }
      rows = ledger.fetch("runs").map do |label, run|
        requests = grouped.fetch(label, [])
        row = { "label" => label, "status" => run.fetch("status"), "error" => run["error"], "calls" => requests.length,
          "repairs" => requests.count { |step| repair_request?(step) },
          "reported_dollars" => amount(requests.reject { |step| step["reserved"] }),
          "unknown_reservations" => requests.count { |step| step["reserved"] },
          "reserved_dollars" => amount(requests.select { |step| step["reserved"] }),
          "observed_seconds" => requests.sum { |step| step["seconds"].to_f }.round(2),
          "provider_models" => requests.filter_map { |step| step["model"] }.uniq,
          "output_statuses" => requests.map { |step| step.dig("response", "status") || "unreported" } }
        row["reference_checks"] = reference_checks(label, run.fetch("data")) if run["data"]
        row
      end
      { "ceiling" => ledger.fetch("ceiling"), "reported_dollars" => amount(steps.reject { |step| step["reserved"] }),
        "reserved_dollars" => amount(steps.select { |step| step["reserved"] }), "trials" => rows }
    end

    def reference_checks(label, data)
      case label.split("/").first
      when "discovery"
        found = data.fetch("endeavors").to_h do |target|
          ids = target.fetch("items").flat_map do |item|
            item.fetch("facts").flat_map { |fact| fact.fetch("source_ids") }
          end
          [ target.fetch("endeavor_id"), ids.uniq ]
        end
        missing = DISCOVERY_REFERENCES.to_h { |target, ids| [ target, ids - found.fetch(target, []) ] }.reject { |_, ids| ids.empty? }
        unexpected = found.except(*DISCOVERY_REFERENCES.keys).reject { |_, ids| ids.empty? }
        { "missing_reference_units" => missing, "negative_targets_with_claims" => unexpected }
      when "verify_clean"
        { "accepted_clean_candidate" => data["valid"] == true && data.fetch("issues").empty? }
      when "full_search"
        cited = data.fetch("items").flat_map { |item| item.fetch("facts").flat_map { |fact| fact.fetch("source_ids") } }
        { "missing_reference_units" => DISCOVERY_REFERENCES.fetch(1) - cited }
      when "verify_discovery", "verify_summary", "verify_summary_recheck"
        expected = label.start_with?("verify_discovery/") ? SEEDED_DISCOVERY : SEEDED_SUMMARY
        cited = data.fetch("issues").flat_map { |issue| issue.fetch("source_ids") }
        { "rejected_candidate" => data.fetch("valid") == false, "seeded_units_unflagged" => expected - cited }
      when "minutes", "minutes_retry"
        minutes_checks(data.fetch("suggestions"))
      when "minutes_long"
        suggestions = data.fetch("suggestions")
        late_motion = suggestions.find { |entry| entry["kind"] == "outcome" && entry["target_id"] == 15 }
        minutes_checks(suggestions).merge("late_motion" => late_motion && late_motion["disposition"] == "adopted" &&
          late_motion.values_at("source_start_line", "source_end_line") == [ 369, 370 ])
      end
    end

    def minutes_checks(suggestions)
      attendance = suggestions.select { |entry| entry["kind"] == "attendance" }
      decisions = suggestions.select { |entry| entry["kind"] == "outcome" }
      outcome = decisions.find { |entry| entry["target_id"] == 14 && entry["outcome_kind"] == "motion" }
      { "attendance" => { 21 => "present", 22 => "excused" }.all? do |target, status|
          attendance.any? { |entry| entry["target_id"] == target && entry["attendance_status"] == status &&
            entry.values_at("source_start_line", "source_end_line") == [ 2, 2 ] }
        end,
        "defeated_motion" => outcome && outcome["disposition"] == "lost" && outcome.values_at("source_start_line", "source_end_line") == [ 4, 5 ],
        "named_mover_only" => outcome && outcome["mover_name"] == "Jordan" && outcome["seconder_name"].nil? }
    end

    def repair_request?(step)
      request = JSON.parse(step.fetch("request")["input"])
      request.is_a?(Hash) && request.key?("repair_findings")
    rescue JSON::ParserError, TypeError
      false
    end

    def amount(steps) = steps.sum(BigDecimal("0")) { |step| BigDecimal(step.fetch("charged")) }.to_s("F")
  end
end
