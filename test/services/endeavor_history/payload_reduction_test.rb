require "test_helper"

class EndeavorHistoryPayloadReductionTest < ActiveSupport::TestCase
  test "compact discovery preserves checkable negatives, supported facts and all outcome IDs" do
    input, complete = discovery_fixture
    encoded = EndeavorHistory::DiscoveryEncoding.encode("shared_discovery", complete)
    decoded = EndeavorHistory::DiscoveryEncoding.decode("shared_discovery", encoded)

    assert_equal decoded, EndeavorHistory::Validate.shared_discovery!(decoded, input)
    assert_equal coverage(complete), coverage(decoded)
    finance = encoded.fetch("endeavors").second.fetch("items").first
    assert_equal [ "finance:motion" ], finance.fetch("outcome_ids")
    assert_equal "no_match", finance.fetch("relevance")
    assert_not finance.key?("facts")
    assert_not finance.key?("reason")
    assert_includes decoded.dig("endeavors", 0, "items", 0, "facts").first.fetch("text"), "$500"
    assert_equal [ "event:title" ], decoded.dig("endeavors", 0, "items", 1, "facts", 0, "source_ids")
    assert_equal [ "untitled:body" ], decoded.dig("endeavors", 1, "items", 2, "facts", 0, "source_ids")

    verify = input.merge("candidate" => complete)
    wire_verify = EndeavorHistory::Provider.wire_input("verify_shared_discovery", verify)
    assert_equal input.fetch("source"), wire_verify.fetch("source")
    assert_equal encoded, wire_verify.fetch("candidate")
    assert_operator JSON.generate(encoded).bytesize, :<, JSON.generate(complete).bytesize
    assert_operator JSON.generate(wire_verify).bytesize, :<, JSON.generate(verify).bytesize
    if ENV["HISTORY_PAYLOAD_REPORT"] == "1"
      puts({ stage: "discovery", pairs: input.fetch("source").fetch("items").size * input.fetch("endeavors").size,
        bytes_out: [ complete, encoded ].map { |payload| JSON.generate(payload).bytesize },
        verifier_bytes_in: [ verify, wire_verify ].map { |payload| JSON.generate(payload).bytesize } }.to_json)
    end
  end

  test "a missing item or outcome, contradictory negative, and bogus citations still fail" do
    input, complete = discovery_fixture
    encoded = EndeavorHistory::DiscoveryEncoding.encode("shared_discovery", complete)

    [
      [ "coverage", ->(candidate) { candidate.dig("endeavors", 0, "items").pop } ],
      [ "coverage", ->(candidate) { candidate.dig("endeavors", 1, "items", 0, "outcome_ids").clear } ],
      [ "invalid_output", ->(candidate) { candidate.dig("endeavors", 1, "items", 0)["facts"] = [ { "text" => "Invented" } ] } ],
      [ "invalid_citation", ->(candidate) { candidate.dig("endeavors", 0, "items", 0, "facts", 0)["source_ids"] = [ "bogus" ] } ]
    ].each do |category, corrupt|
      changed = encoded.deep_dup
      corrupt.call(changed)
      error = assert_raises(EndeavorHistory::Error) do
        data = EndeavorHistory::DiscoveryEncoding.decode("shared_discovery", changed)
        EndeavorHistory::Validate.shared_discovery!(data, input)
      end
      assert_equal category, error.category
    end

    wrong = encoded.deep_dup
    wrong.dig("endeavors", 1, "items")[2] = { "key" => "untitled", "relevance" => "no_match", "outcome_ids" => [] }
    decoded = EndeavorHistory::DiscoveryEncoding.decode("shared_discovery", wrong)
    assert_equal decoded, EndeavorHistory::Validate.shared_discovery!(decoded, input)
    missing = coverage(complete).flatten - coverage(decoded).flatten
    report = { "valid" => missing.empty?, "issues" => [ { "message" => "Missed the untagged report.", "source_ids" => missing } ] }
    assert_equal [ "untitled:body" ], missing
    assert_equal "verification_failed", assert_raises(EndeavorHistory::Error) {
      EndeavorHistory::Validate.verification!(report, input.fetch("source").fetch("items").flat_map { |item| item.fetch("units").pluck("id") })
    }.category
  end

  private

  def discovery_fixture
    motion = { "id" => "finance:motion", "kind" => "outcome", "text" => "Allocate $500 for the Car Show from the Building Reserve.",
      "outcome" => { "disposition" => "adopted" } }
    reserve = { "id" => "finance:body", "kind" => "body", "text" => "The separate reserve certificate renews at 4 percent in December." }
    date = { "id" => "event:title", "kind" => "title", "text" => "Car Show: August 14, 2027" }
    outreach = { "id" => "untitled:body", "kind" => "body", "text" => "Veteran outreach check-ins were deferred to January." }
    items = [
      { "key" => "finance", "title" => "Mixed financial report", "units" => [ reserve, motion ] },
      { "key" => "event", "title" => date.fetch("text"), "units" => [ date ] },
      { "key" => "untitled", "title" => "", "units" => [ outreach ] }
    ] + Array.new(30) { |index| { "key" => "routine-#{index}", "title" => "Procedural item #{index + 1}", "units" => [] } }
    targets = [ { "id" => 1, "title" => "Car Show" }, { "id" => 2, "title" => "Veteran Outreach" }, { "id" => 3, "title" => "Building Reserve" } ]
    accepted = { 1 => [ motion, date ], 2 => [ outreach ], 3 => [ reserve, motion ] }
    entries = targets.map do |target|
      facts = accepted.fetch(target.fetch("id")).index_by { |unit| unit.fetch("id") }
      coverage = items.map do |item|
        units = item.fetch("units")
        related = units.select { |unit| facts.key?(unit.fetch("id")) }
        { "key" => item.fetch("key"), "relevance" => related.empty? ? "no_match" : "related",
          "reason" => related.empty? ? "The source item does not apply to this Endeavor." : "The source connects this fact to the target.",
          "facts" => related.map { |unit| { "text" => unit.fetch("text"), "kind" => "report", "source_ids" => [ unit.fetch("id") ] } },
          "outcomes" => units.select { |unit| unit["kind"] == "outcome" }.map do |unit|
            { "source_id" => unit.fetch("id"), "relevant" => related.include?(unit), "reason" => "The fixture records the assessment." }
          end }
      end
      { "endeavor_id" => target.fetch("id"), "items" => coverage }
    end
    [ { "endeavors" => targets, "source" => { "items" => items } }, { "endeavors" => entries } ]
  end

  def coverage(data)
    data.fetch("endeavors").map do |target|
      target.fetch("items").flat_map { |item| item.fetch("facts").flat_map { |fact| fact.fetch("source_ids") } }
    end
  end
end
