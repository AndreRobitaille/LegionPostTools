module EndeavorHistory
  module SummarySource
    module_function

    def project(meetings)
      meetings.filter_map do |meeting|
        facts = meeting.fetch("facts")
        next if facts.empty?

        cited = facts.flat_map { |fact| fact.fetch("source_ids") }.to_set
        items = meeting.fetch("items").filter_map do |item|
          passages = item.fetch("units").select { |unit| cited.include?(unit.fetch("id")) }
          item.merge("units" => passages) if passages.any?
        end
        meeting.slice("revision_id", "meeting_id", "date", "meeting_body").merge("items" => items, "facts" => facts)
      end
    end
  end
end
