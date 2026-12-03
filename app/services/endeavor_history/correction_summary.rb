module EndeavorHistory
  module CorrectionSummary
    module_function

    def rebind(payload, meetings, corrections)
      previous = payload.fetch("evidence").index_by { |meeting| meeting.fetch("revision_id") }
      replacements = {}
      fact_ids = {}
      meetings.each do |meeting|
        correction = corrections[meeting.fetch("revision_id")]
        next unless correction && (prior = previous[correction.previous.fetch("revision_id")])

        source_ids = correction.equivalent_source_ids
        ids = equivalent_fact_ids(prior.fetch("facts"), meeting.fetch("facts"), source_ids)
        next unless ids

        fact_ids.merge!(ids)
        replacements[prior.fetch("revision_id")] = [ meeting, source_ids ]
      end

      payload.merge(
        "overview" => rebind_claims(payload.fetch("overview"), fact_ids),
        "meetings" => payload.fetch("meetings").map { |account| rebind_account(account, replacements, fact_ids) },
        "evidence" => previous.map { |id, meeting| replacements.key?(id) ? replacements.fetch(id).first : meeting }
      )
    end

    def equivalent_fact_ids(before, after, source_ids)
      rebound = before.map do |fact|
        citations = fact.fetch("source_ids").map { |id| source_ids[id] }
        return if citations.any?(&:nil?)

        fact.except("id").merge("source_ids" => citations)
      end
      return unless rebound == after.map { |fact| fact.except("id") }

      before.pluck("id").zip(after.pluck("id")).to_h
    end

    def rebind_claims(claims, fact_ids)
      claims.map { |claim| claim.merge("fact_ids" => claim.fetch("fact_ids").map { |id| fact_ids.fetch(id, id) }) }
    end

    def rebind_account(account, replacements, fact_ids)
      replacement, source_ids = replacements[account.fetch("revision_id")]
      return account unless replacement

      account.merge(
        "revision_id" => replacement.fetch("revision_id"),
        "headline" => rebind_claims([ account.fetch("headline") ], fact_ids).sole,
        "claims" => rebind_claims(account.fetch("claims"), fact_ids),
        "decision_titles" => account.fetch("decision_titles").map do |decision|
          decision.merge("source_id" => source_ids.fetch(decision.fetch("source_id")))
        end
      )
    end
  end
end
