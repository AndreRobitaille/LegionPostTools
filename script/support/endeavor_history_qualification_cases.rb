module EndeavorHistoryComparison
  class QualificationCases
    def initialize(snapshot)
      @snapshot = snapshot
      @membership = snapshot.fetch("documents").first
      @items = @membership.fetch("items").index_by { |item| item.fetch("key") }
    end

    def discovery_verification
      targets = @snapshot.fetch("targets").select { |target| target.fetch("id").in?([ 1, 3, 8 ]) }
      entries = targets.map do |target|
        id = target.fetch("id")
        { "endeavor_id" => id, "items" => @items.values.map { |item| candidate_item(item, seeded_facts(id, item.fetch("key"))) } }
      end
      { "endeavors" => targets, "catalog" => @snapshot.fetch("catalog"), "source" => @membership, "candidate" => { "endeavors" => entries } }
    end

    def clean_verification
      source = pec_document
      target = @snapshot.fetch("targets").first
      items = source.fetch("items").map do |item|
        unit = item.fetch("units").sole
        kind = unit.fetch("kind") == "outcome" ? "decision" : "commitment"
        candidate_item(item, [ fact(unit.fetch("text"), kind, unit.fetch("id")) ])
      end
      { "endeavors" => [ target ], "catalog" => @snapshot.fetch("catalog"), "source" => source,
        "candidate" => { "endeavors" => [ { "endeavor_id" => target.fetch("id"), "items" => items } ] } }
    end

    def summary_input
      older_facts = [
        [ "Only west-wing electrical work was nearly finished.", "report" ],
        [ "The roof estimate had not arrived.", "uncertainty" ],
        [ "The committee recommended a $7,500 roof allowance without a membership vote.", "proposal" ]
      ].each_with_index.map do |(text, kind), index|
        fact(text, kind, "r9001:renovation:body:0").merge("id" => "e1:r9001:renovation:fact:#{index}")
      end
      newer_facts = [
        fact("The procurement deadline is November 30, 2026.", "commitment", "r9002:deadline:title").merge("id" => "e1:r9002:deadline:fact:0"),
        fact("The committee adopted a motion authorizing up to $800 for west-wing wire.", "decision", "r9002:purchase:outcome:0")
          .merge("id" => "e1:r9002:purchase:fact:0")
      ]
      original = @membership.merge("items" => [ @items.fetch("renovation") ], "facts" => older_facts)
      replacement = pec_document.merge("facts" => newer_facts)
      { "endeavor" => @snapshot.fetch("targets").first.slice("id", "title", "summary"), "guidance" => "",
        "meetings" => EndeavorHistory::SummarySource.project([ original, replacement ]), "account_revision_ids" => [ 9001, 9002 ] }
    end

    def summary_verification
      input = summary_input
      older, newer = input.fetch("meetings")
      claims = ->(meeting) { meeting.fetch("facts").map { |entry| { "text" => entry.fetch("text"), "fact_ids" => [ entry.fetch("id") ] } } }
      input.merge("candidate" => {
        "overview" => [ { "text" => "The committee authorized up to $800 for west-wing wire and the roof estimate is still pending.",
          "fact_ids" => [ "e1:r9002:purchase:fact:0", "e1:r9001:renovation:fact:1" ] } ],
        "meetings" => [
          { "revision_id" => 9001, "headline" => { "text" => "Roof work approved", "fact_ids" => [ "e1:r9001:renovation:fact:2" ] },
            "claims" => claims.call(older), "decision_titles" => [] },
          { "revision_id" => 9002, "headline" => { "text" => "West-wing wire authorized", "fact_ids" => [ "e1:r9002:purchase:fact:0" ] },
            "claims" => claims.call(newer), "decision_titles" => [ { "text" => "Buy wire for exactly $800", "source_id" => "r9002:purchase:outcome:0" } ] }
        ]
      })
    end

    def minutes_input
      transcript = MinutesDrafting::SourceDocument.new(<<~TEXT)
        Chair: This meeting is called to order.
        Adjutant Patel: Roll call. Commander Rivera is present. Service Officer Morgan is excused.
        Treasurer Casey: The supply cabinet needs a new lock. The lowest quote is $240.
        Jordan: I move to spend up to $250 to replace the supply cabinet lock.
        Chair: The motion was seconded. Two in favor and six opposed. The motion is defeated.
        Adjutant Patel: The next review is December 17. I will bring a second quote then.
        Member: Could someone host a giveaway someday?
      TEXT
      {
        "meeting" => { "title" => "Synthetic Membership Meeting", "starts_at" => "2026-12-01T19:00:00-06:00", "location_name" => "Test Post hall" },
        "outline" => [ { "minutes_section_id" => 1, "title" => "Business", "items" => [
          { "minutes_item_id" => 14, "title" => "Supply cabinet repair", "behavior_type" => "business_item" }
        ] } ],
        "attendance" => [
          { "minutes_attendance_entry_id" => 21, "office_name" => "Commander", "agenda_person_name" => "Rivera", "current_status" => "not_recorded" },
          { "minutes_attendance_entry_id" => 22, "office_name" => "Service Officer", "agenda_person_name" => "Morgan", "current_status" => "not_recorded" }
        ],
        "available_endeavors" => [], "numbered_transcript" => transcript.rendered
      }
    end

    def long_minutes_input
      input = minutes_input
      outline = input.fetch("outline").sole.fetch("items")
      outline << { "minutes_item_id" => 15, "title" => "Hall inspection", "behavior_type" => "business_item" }
      opening = input.fetch("numbered_transcript").lines.map { |line| line.sub(/\AL\d+ /, "").strip }
      procedural = Array.new(360) { |index| "Chair: Filed procedural note #{index + 1} for reference. No discussion or action was requested." }
      closing = [
        "Adjutant Patel: Hall inspection report. The inspection is scheduled for January 7, and the east entrance needs to remain clear.",
        "Robin: I move to authorize up to $75 for temporary east entrance signs for the hall inspection.",
        "Chair: The motion was seconded and adopted, seven in favor and one opposed."
      ]
      input["numbered_transcript"] = MinutesDrafting::SourceDocument.new((opening + procedural + closing).join("\n")).rendered
      input
    end

    private

    def seeded_facts(target, key)
      case [ target, key ]
      when [ 1, "renovation" ]
        [ fact("Only west-wing electrical work was nearly finished. No roof estimate or vote was recorded on the proposed $7,500 allowance.", "report", "r9001:renovation:body:0") ]
      when [ 3, "finance" ]
        [ fact("The 2027 event had no receipts yet.", "report", "r9001:finance:body:1") ]
      when [ 3, "annual" ]
        [ fact("The August 14, 2027 date depends on city approval.", "proposal", "r9001:annual:title", "r9001:annual:body:0"),
          fact("The chair will request a permit by December 1. No permit has been granted.", "commitment", "r9001:annual:body:0"),
          fact("The park reservation motion was adopted.", "decision", "r9001:annual:outcome:0") ]
      when [ 8, "opening" ]
        [ fact("Veteran Outreach received a thank-you letter.", "report", "r9001:opening:body:0") ]
      else
        []
      end
    end

    def candidate_item(item, facts)
      cited = facts.flat_map { |entry| entry.fetch("source_ids") }
      { "key" => item.fetch("key"), "relevance" => facts.empty? ? "no_match" : "related", "reason" => "Assessment under review.",
        "facts" => facts, "outcomes" => item.fetch("units").select { |unit| unit["kind"] == "outcome" }.map do |unit|
          { "source_id" => unit.fetch("id"), "relevant" => cited.include?(unit.fetch("id")), "reason" => "Assessment under review." }
        end }
    end

    def fact(text, kind, *ids) = { "text" => text, "kind" => kind, "source_ids" => ids }

    def pec_document
      { "revision_id" => 9002, "meeting_id" => 901, "date" => "2026-11-10T19:00:00-06:00", "meeting_body" => "Synthetic Post Executive Committee meeting",
        "items" => [
          { "key" => "deadline", "title" => "Procurement deadline November 30, 2026", "section" => "Building renovation", "primary_endeavor_id" => 1,
            "units" => [ { "id" => "r9002:deadline:title", "kind" => "title", "text" => "Procurement deadline November 30, 2026" } ] },
          { "key" => "purchase", "title" => "West-wing wire purchase", "section" => "Building renovation", "primary_endeavor_id" => 1,
            "units" => [ { "id" => "r9002:purchase:outcome:0", "kind" => "outcome", "text" => "Adopted a motion authorizing up to $800 for west-wing wire.",
              "outcome" => { "disposition" => "adopted" } } ] }
        ] }
    end
  end
end
