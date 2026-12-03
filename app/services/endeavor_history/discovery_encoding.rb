module EndeavorHistory
  module DiscoveryEncoding
    module_function

    def encode(stage, data)
      transform(stage, data) do |entry|
        common = entry.slice("key", "relevance")
        case entry.fetch("relevance")
        when "no_match", "ambiguous"
          common["reason"] = entry.fetch("reason") if entry["relevance"] == "ambiguous"
          common.merge("outcome_ids" => entry.fetch("outcomes").pluck("source_id"))
        when "related"
          common.merge(entry.slice("reason", "facts"),
            "outcomes" => entry.fetch("outcomes").map { |outcome| outcome.slice("source_id", "relevant") })
        else
          raise Error, "invalid_output"
        end
      end
    end

    def decode(stage, data)
      transform(stage, data) do |entry|
        case entry.fetch("relevance")
        when "no_match", "ambiguous"
          ambiguous = entry["relevance"] == "ambiguous"
          expected = %w[key relevance outcome_ids]
          expected << "reason" if ambiguous
          raise Error, "invalid_output" unless entry.keys.sort == expected.sort

          outcomes = entry.fetch("outcome_ids").map { |id| assessment(id, false) }
          entry.except("outcome_ids").merge("reason" => ambiguous ? entry.fetch("reason") : "No match.",
            "facts" => [], "outcomes" => outcomes)
        when "related"
          raise Error, "invalid_output" unless entry.keys.sort == %w[facts key outcomes reason relevance]

          entry.merge("outcomes" => entry.fetch("outcomes").map { |outcome| assessment(outcome.fetch("source_id"), outcome.fetch("relevant")) })
        else
          raise Error, "invalid_output"
        end
      end
    end

    def transform(stage, data, &block)
      case stage
      when "discovery"
        data.merge("items" => data.fetch("items").map(&block))
      when "shared_discovery"
        data.merge("endeavors" => data.fetch("endeavors").map { |target| transform("discovery", target, &block) })
      else
        data
      end
    rescue KeyError, TypeError, NoMethodError
      raise Error, "invalid_output"
    end

    def assessment(id, relevant)
      { "source_id" => id, "relevant" => relevant, "reason" => relevant ? "Relevant outcome." : "No match for this outcome." }
    end
  end
end
