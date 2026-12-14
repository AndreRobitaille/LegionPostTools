module Ai
  class Spending
    Month = Data.define(:date, :calls, :routine, :projects, :missing) do
      def total = routine + projects
    end
    Work = Data.define(:meeting, :project_id, :count, :month, :whole, :missing, :retries, :status, :key)

    def initialize(organization, report)
      @organization = organization
      @report = report
      @all = AiAttempt.where(organization:).dispatched
      @month = report.attempts.dispatched
    end

    def months
      @months ||= begin
        dates = 12.times.map { |offset| @report.period - offset.months }
        data = @all.where(period: dates).group(:period).pluck(:period, Arel.sql("COUNT(*)"),
          Arel.sql("SUM(#{AiAttempt::EXPENSE}) FILTER (WHERE NOT project)"),
          Arel.sql("SUM(#{AiAttempt::EXPENSE}) FILTER (WHERE project)"),
          Arel.sql("COUNT(*) FILTER (WHERE #{AiAttempt::EXPENSE} IS NULL)")).index_by(&:first)
        dates.map do |date|
          _, count, routine, projects, missing = data[date]
          Month.new(date, count.to_i, routine.to_d, projects.to_d, missing.to_i)
        end
      end
    end

    def work
      @work ||= begin
        selected = @month.to_a
        meetings = @organization.meetings.includes(:meeting_body).where(id: selected.map(&:meeting_id)).index_by(&:id)
        projects = selected.select(&:project?).map { |entry| entry.task_id || entry.source_id }
        related = @all.where(meeting_id: meetings.keys).or(@all.where(project: true, task_id: projects))
        groups = related.where.not(period: @report.period).to_a.group_by { |call| work_key(call) }
        selected.group_by { |call| work_key(call) }.map do |key, calls|
          whole = calls + groups.fetch(key, [])
          last = whole.max_by { |a| [ a.created_at, a.id ] }
          Work.new(meetings[last.meeting_id], last.project? ? key.last : nil, whole.size,
            total(calls), total(whole), whole.count { |a| !a.expense },
            whole.count { |a| a.purpose.in?(%w[retry repair]) }, outcome(last), key)
        end.sort_by { |work| -work.month.to_d }
      end
    end

    def reviews
      @reviews ||= MinutesDraftSuggestion.joins(minutes_draft_run: :meeting_minutes)
        .where(meeting_minutes: { organization_id: @organization.id }, minutes_draft_run_id: drafts)
        .group(:review_state).count
    end

    def seconds
      MinutesDraftRun.joins(:meeting_minutes).where(meeting_minutes: { organization_id: @organization.id },
        id: drafts, status: "succeeded").pick(Arel.sql("AVG(EXTRACT(EPOCH FROM completed_at - started_at))"))&.round
    end

    def failed_calls = @month.where(status: "failed")
    def retries = @month.where(purpose: %w[repair retry]).count
    def successes = @month.where(status: "succeeded").count

    private

    def total(calls)
      costs = calls.filter_map(&:expense)
      costs.sum if costs.any?
    end

    def drafts = @month.where(workflow: "minutes").select(:source_id)

    def work_key(call)
      return [ :project, call.task_id || call.source_id ] if call.project?
      return [ :meeting, call.meeting_id ] if call.meeting_id
      [ call.workflow, call.source_id ]
    end

    def outcome(last)
      return last.status unless last.workflow == "history"

      @statuses ||= EndeavorHistoryRun.joins(:endeavor).where(endeavors: { organization_id: @organization.id },
        id: @all.where(workflow: "history").select(:source_id)).pluck(:id, :status).to_h
      @statuses[last.source_id] || last.status
    end
  end
end
