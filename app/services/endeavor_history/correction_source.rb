module EndeavorHistory
  class CorrectionSource
    CROSS_ITEM_REFERENCE = /\b(?:
      (?:see|refer(?:red|ring)?\s+to|as\s+(?:noted|reported|stated|discussed))\s+
        (?:the\s+)?(?:above|below|earlier|later|previous|following|next|other|another)
      |(?:above|below|earlier|previous|following|next|other)\s+(?:item|report|motion|section)
      |(?:same|aforementioned)\s+(?:project|event|decision|motion|amount|account|fund|item|report)
    )\b/ix

    attr_reader :previous, :replacement

    def initialize(previous:, replacement:)
      @previous = previous
      @replacement = replacement
      @before = previous.fetch("items").index_by { |item| item.fetch("key") }
      @after = replacement.fetch("items").index_by { |item| item.fetch("key") }
    end

    def full_review?
      return true if previous.except("revision_id", "sha256", "items") != replacement.except("revision_id", "sha256", "items")
      return true if (@before.keys & @after.keys) != (@after.keys & @before.keys)

      shared_keys = @before.keys & @after.keys
      return true if shared_keys.any? { |key| heading(@before.fetch(key)) != heading(@after.fetch(key)) }
      return false if unchanged_keys.size == @before.size && unchanged_keys.size == @after.size

      [ @before, @after ].any? do |items|
        items.values.any? { |item| item.fetch("units").any? { |unit| unit.fetch("text").match?(CROSS_ITEM_REFERENCE) } }
      end
    end

    def changed_items
      return @after.values if full_review?

      @after.except(*unchanged_keys).values
    end

    def retained_coverage(entries)
      return [] if full_review?

      retained = entries.index_by { |entry| entry.fetch("key") }
      unchanged_keys.map do |key|
        entry = retained.fetch(key)
        entry.merge(
          "facts" => entry.fetch("facts").map { |fact| fact.merge("source_ids" => fact.fetch("source_ids").map { |id| equivalent_source_ids.fetch(id) }) },
          "outcomes" => entry.fetch("outcomes").map { |outcome| outcome.merge("source_id" => equivalent_source_ids.fetch(outcome.fetch("source_id"))) }
        )
      end
    end

    # Match only the same normalized passage at the same unit within an item.
    def equivalent_source_ids
      @equivalent_source_ids ||= (@before.keys & @after.keys).each_with_object({}) do |key, matches|
        old_item = @before.fetch(key)
        new_item = @after.fetch(key)
        next unless heading(old_item) == heading(new_item)

        new_units = new_item.fetch("units").index_by { |unit| unit_key(unit, replacement) }
        old_item.fetch("units").each do |unit|
          current = new_units[unit_key(unit, previous)]
          if current && unit.except("id") == current.except("id")
            matches[unit.fetch("id")] = current.fetch("id")
          end
        end
      end
    end

    private

    def unchanged_keys
      @unchanged_keys ||= (@after.keys & @before.keys).select do |key|
        normalized_item(@before.fetch(key)) == normalized_item(@after.fetch(key))
      end
    end

    def normalized_item(item)
      item.merge("units" => item.fetch("units").map { |unit| unit.except("id") })
    end

    def heading(item) = item.values_at("title", "section")

    def unit_key(unit, document) = unit.fetch("id").delete_prefix("r#{document.fetch('revision_id')}:")
  end
end
