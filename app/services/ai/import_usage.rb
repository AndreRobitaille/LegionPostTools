module Ai
  # One retrospective entry per existing submission. Project only safe metadata
  # out of JSONB inside PostgreSQL, keeping generated text out of this process.
  class ImportUsage
    def self.call
      Organization.find_each { |organization| new(organization).call }
    end

    def initialize(organization)
      @organization = organization
    end

    def call
      drafts = MinutesDraftRun.joins(:meeting_minutes).where(meeting_minutes: { organization_id: @organization.id })
        .where.not(started_at: nil)
      drafts.find_each do |run|
        import("minutes", run, run.started_at, run.attributes,
          stage: "minutes", purpose: run.retry_of_id ? "retry" : "meeting", model: run.model, reasoning: run.reasoning_effort)
      end

      histories = EndeavorHistoryRun.joins(:endeavor).where(endeavors: { organization_id: @organization.id })
      histories.select(:id, :status, :requested_by_id, :created_at, :error_category).find_each do |run|
        steps(run).each_with_index do |step, index|
          next if step["reused"]

          time = step["at"].present? ? Time.iso8601(step["at"]) : run.created_at
          metadata = step["reserved"] ? step.except(*AiAttempt::USAGE) : step
          import("history", run, time, metadata, sequence: index,
            stage: step["stage"] || "history", purpose: step["repair"] ? "repair" : "legacy",
            model: step["model"] || "unknown", reasoning: step["reasoning"])
        end
      end
    end

    private

    def steps(run)
      run.class.connection_pool.with_connection do |connection|
        connection.select_values(<<~SQL).map { |value| JSON.parse(value) }
          SELECT jsonb_build_object(
            'stage', s->'stage', 'at', s->'at', 'reused', s->'reused', 'reserved', s->'reserved',
            'model', s->'model', 'reasoning', s->'reasoning', 'repair', s ? 'repair',
            'request_id', s->'request_id', 'response_id', s->'response_id',
            'input_tokens', s->'input_tokens', 'output_tokens', s->'output_tokens',
            'cache_write_tokens', s->'cache_write_tokens', 'cached_input_tokens', s->'cached_input_tokens',
            'reasoning_tokens', s->'reasoning_tokens', 'total_tokens', s->'total_tokens'
          )::text
          FROM endeavor_history_runs, jsonb_array_elements(steps) AS s
          WHERE id = #{Integer(run.id)}
        SQL
      end
    end

    def import(workflow, run, time, metadata, sequence: 0, **attributes)
      AiAttempt.find_or_create_by!(workflow:, source_id: run.id, sequence:) do |entry|
        entry.assign_attributes(**attributes, organization: @organization, historical: true,
          actor_id: run.requested_by_id, reason: run.error_category, created_at: time,
          status: run.status == "running" ? "pending" : run.status, rates: Pricing.rates(attributes[:model]),
          period: time.in_time_zone(@organization.calendar_time_zone).to_date.beginning_of_month)
        entry.assign_usage(metadata)
      end
    end
  end
end
