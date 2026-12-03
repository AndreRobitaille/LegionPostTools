require "test_helper"

class EndeavorHistoryConfirmedLinkComparisonTest < ActiveSupport::TestCase
  # Illustrative common writing/checking cost from the revised synthetic composition case.
  COMMON_COMPOSITION_DOLLARS = 0.022344
  TARGETS = [
    { "id" => 1, "title" => "Car Show" },
    { "id" => 2, "title" => "Building Reserve" },
    { "id" => 3, "title" => "Veteran Outreach" }
  ].freeze

  test "primary-first discovery must pay for fallback when a linked report has a secondary match" do
    fixtures = {
      linked_only: {
        item: item("linked", title: "Car Show report", primary: 1, body: "The Car Show has six confirmed volunteers."),
        references: { 1 => %w[linked:body] }
      },
      untagged: {
        item: item("untagged", title: "New business", body: "Members considered buying tents for the Car Show.",
          outcome: { "text" => "Buy two tents for the Car Show.", "disposition" => "lost" }),
        references: { 1 => %w[untagged:body untagged:outcome] }
      },
      mixed: {
        item: item("mixed", title: "Finance report", primary: 1, body: "The Building Reserve certificate matures December 8.",
          outcome: { "text" => "Allocate $250 to the Car Show from the operating account.", "disposition" => "adopted" }),
        references: { 1 => %w[mixed:outcome], 2 => %w[mixed:body] }
      }
    }

    reports = fixtures.transform_values do |fixture|
      source = { "revision_id" => 1, "items" => [ fixture.fetch(:item) ] }
      reference = fixture.fetch(:references)
      complete = compare(source, reference, primary_first: false)
      narrowed = compare(source, reference, primary_first: true)

      assert_equal complete.fetch(:facts), narrowed.fetch(:facts)
      assert_equal TARGETS.size, narrowed.fetch(:verified_pairs)
      [ complete.except(:facts), narrowed.except(:facts) ]
    end

    assert_equal [ 2, 2 ], reports.fetch(:linked_only).pluck(:discovery_calls)
    assert_operator reports.fetch(:linked_only).last.fetch(:wire_bytes), :<, reports.fetch(:linked_only).first.fetch(:wire_bytes)
    assert_equal reports.fetch(:untagged).first, reports.fetch(:untagged).last
    assert_equal [ 2, 4 ], reports.fetch(:mixed).pluck(:discovery_calls)
    assert_equal [ 6, 8 ], reports.fetch(:mixed).pluck(:pipeline_calls)
    assert_operator reports.fetch(:mixed).last.fetch(:wire_bytes), :>, reports.fetch(:mixed).first.fetch(:wire_bytes)
    assert_operator reports.fetch(:mixed).last.fetch(:modeled_cost_per_history), :>, reports.fetch(:mixed).first.fetch(:modeled_cost_per_history)
    puts JSON.pretty_generate(reports) if ENV["CONFIRMED_LINK_REPORT"] == "1"
  end

  private

  def item(key, title:, body:, primary: nil, outcome: nil)
    units = [ { "id" => "#{key}:body", "kind" => "body", "text" => body } ]
    units << { "id" => "#{key}:outcome", "kind" => "outcome", "text" => outcome.fetch("text"), "outcome" => outcome } if outcome
    { "key" => key, "title" => title, "primary_endeavor_id" => primary, "units" => units }
  end

  def compare(source, reference, primary_first:)
    input = { "source" => source, "endeavors" => TARGETS, "catalog" => TARGETS }
    item = source.fetch("items").sole
    eligible = TARGETS.pluck("id")
    primary_id = item["primary_endeavor_id"]
    scoped = primary_first && primary_id.in?(eligible)
    candidate = candidate_for(item, reference, scoped ? [ primary_id ] : eligible)
    extraction = scoped ? input.merge("requested_pairs" => { item.fetch("key") => [ primary_id ] }) : input
    result = scoped ? candidate.merge("endeavors" => candidate.fetch("endeavors").select { |entry| entry["endeavor_id"] == primary_id }) : candidate
    EndeavorHistory::Validate.shared_discovery!(candidate, input)
    found = cited_units(candidate)
    missing = reference.flat_map { |target, ids| ids - found.fetch(target, []) }
    accepted = found == reference
    review = { "valid" => accepted,
      "issues" => accepted ? [] : [ { "message" => "Missed secondary association.", "source_ids" => missing } ] }
    input_bytes = [ extraction, input.merge("candidate" => candidate) ].sum { |payload| JSON.generate(payload).bytesize }
    output_bytes = [ result, review ].sum { |payload| JSON.generate(payload).bytesize }
    calls = 2
    unless accepted
      assert scoped, "Complete discovery must match the hand-scored reference"
      fallback = compare(source, reference, primary_first: false)
      input_bytes += fallback.fetch(:input_bytes)
      output_bytes += fallback.fetch(:output_bytes)
      calls += fallback.fetch(:discovery_calls)
      found = fallback.fetch(:facts)
    end
    bytes = input_bytes + output_bytes
    # Standard GPT-6 Astra at an illustrative four UTF-8 bytes per token, plus the same composition cost.
    modeled = COMMON_COMPOSITION_DOLLARS + (input_bytes * 10 + output_bytes * 50).fdiv(4_000_000 * found.size)
    { discovery_calls: calls, pipeline_calls: calls + 2 * found.size, wire_bytes: bytes,
      input_bytes: input_bytes, output_bytes: output_bytes, bytes_per_accepted_history: (bytes.fdiv(found.size)).round,
      modeled_cost_per_history: modeled.round(6), verified_pairs: eligible.size, facts: found }
  end

  def candidate_for(item, reference, requested)
    entries = TARGETS.map do |target|
      id = target.fetch("id")
      relevant = requested.include?(id) ? reference.fetch(id, []) : []
      units = item.fetch("units")
      facts = units.select { |unit| relevant.include?(unit.fetch("id")) }.map do |unit|
        { "text" => unit.fetch("text"), "kind" => unit["kind"] == "outcome" ? "decision" : "report", "source_ids" => [ unit.fetch("id") ] }
      end
      outcomes = units.select { |unit| unit["kind"] == "outcome" }.map do |unit|
        { "source_id" => unit.fetch("id"), "relevant" => relevant.include?(unit.fetch("id")), "reason" => "Synthetic outcome check." }
      end
      { "endeavor_id" => id, "items" => [ { "key" => item.fetch("key"), "relevance" => relevant.empty? ? "no_match" : "related",
        "reason" => "Synthetic source assessment.", "facts" => facts, "outcomes" => outcomes } ] }
    end
    { "endeavors" => entries }
  end

  def cited_units(candidate)
    candidate.fetch("endeavors").each_with_object({}) do |entry, results|
      ids = entry.fetch("items").sole.fetch("facts").flat_map { |fact| fact.fetch("source_ids") }
      results[entry.fetch("endeavor_id")] = ids if ids.any?
    end
  end
end
