module EndeavorHistory
  class SharedRepair
    def self.plan(input, findings)
      return unless findings&.fetch("category") == "verification_failed"

      new(input, findings).tap { |repair| return unless repair.localizable? }
    rescue KeyError, TypeError, NoMethodError
      nil
    end

    def initialize(input, findings)
      @input = input
      @findings = findings
      @items = input.fetch("source").fetch("items")
      @targets = input.fetch("endeavors")
      @candidate = findings.fetch("candidate")
    end

    def localizable?
      issues = @findings.fetch("verification").fetch("issues")
      return false if issues.empty?

      known_targets = @candidate.fetch("endeavors").reject { |entry| Validate.ambiguous_item_keys(entry).any? }.pluck("endeavor_id")
      unit_keys = @items.each_with_object({}) do |item, keys|
        item.fetch("units").each { |unit| keys[unit.fetch("id")] = item.fetch("key") }
      end
      @pairs = issues.flat_map do |issue|
        locations = issue.fetch("locations")
        return false unless locations.is_a?(Array) && locations.any?

        cited_keys = issue.fetch("source_ids").map { |id| unit_keys.fetch(id) }.uniq
        return false unless cited_keys.sort == locations.pluck("item_key").uniq.sort
        return false unless (locations.pluck("endeavor_id") - known_targets).empty?

        locations.map { |location| location.values_at("endeavor_id", "item_key") }
      end.uniq
      @target_ids = @pairs.map(&:first).uniq
      @item_keys = @pairs.map(&:last).uniq
      @target_ids.size * @item_keys.size < @targets.size * @items.size
    end

    def request
      selected_items = @items.select { |item| @item_keys.include?(item.fetch("key")) }
      selected_targets = @targets.select { |target| @target_ids.include?(target.fetch("id")) }
      previous = @candidate.fetch("endeavors").filter_map do |target|
        next unless @target_ids.include?(target.fetch("endeavor_id"))

        target.merge("items" => target.fetch("items").select { |item| @item_keys.include?(item.fetch("key")) })
      end
      @input.merge("source" => @input.fetch("source").merge("items" => selected_items), "endeavors" => selected_targets,
        "repair_findings" => @findings.merge("scope" => "localized", "candidate" => { "endeavors" => previous }))
    end

    def merge(candidate, request)
      Validate.shared_discovery!(candidate, request)
      repaired = candidate.fetch("endeavors").index_by { |target| target.fetch("endeavor_id") }
      @candidate.merge("endeavors" => @candidate.fetch("endeavors").map do |target|
        id = target.fetch("endeavor_id")
        next target unless repaired.key?(id)

        replacement = repaired.fetch(id).fetch("items").index_by { |item| item.fetch("key") }
        target.merge("items" => target.fetch("items").map do |item|
          key = item.fetch("key")
          @pairs.include?([ id, key ]) ? replacement.fetch(key) : item
        end)
      end)
    end
  end
end
