module Ai
  class Forecast
    Quote = Data.define(:low, :high, :count) do
      def times(quantity) = self.class.new(low * quantity, high * quantity, count)
    end
    Visit = Data.define(:meeting, :quote, :same_body)
    Comparison = Data.define(:stage, :model, :baseline, :alternative, :included, :missing) do
      def difference = baseline - alternative
    end

    attr_reader :settings, :report, :models

    def initialize(settings, report)
      @settings = settings
      @organization = settings.organization
      @report = report
      @models = settings.active_models
      @recent = AiAttempt.where(organization: @organization, period: (report.period - 12.months)..report.period).dispatched
    end

    def remaining
      return unless settings.monthly_limit
      [ settings.monthly_limit - report.committed, 0 ].max
    end

    def project_room
      return unless remaining && report.unknown.zero?
      [ remaining, [ settings.project_limit - report.project_committed, 0 ].max ].min
    end

    def upcoming
      @upcoming ||= schedule.where(starts_at: ...next_month_start).map { |meeting| visit(meeting) }
    end

    def next_meeting
      meeting = schedule.where(starts_at: next_month_start..).first
      visit(meeting) if meeting
    end

    def upcoming_cost
      return if upcoming.any? { |visit| visit.quote.nil? }

      Quote.new(upcoming.sum { |visit| visit.quote.low }, upcoming.sum { |visit| visit.quote.high }, upcoming.size)
    end

    def month_end
      return unless upcoming_cost && report.unknown.zero?

      Quote.new(report.spent + upcoming_cost.low, report.committed + upcoming_cost.high, upcoming.size)
    end

    def annual
      return if samples.empty?

      completed = samples.select { |meeting, _| meeting.starts_at.in_time_zone(report.zone).to_date < report.period }
      return if completed.size < 3

      first = completed.keys.map(&:starts_at).min.in_time_zone(report.zone)
      months = (report.period.year - first.year) * 12 + report.period.month - first.month
      return if months < 3

      quote(completed.values).times(completed.size * 12.to_d / months)
    end

    def meeting_quote = quote(samples.values)

    def project_quote
      @project_quote ||= begin
        projects = @recent.where(project: true).group_by { |a| a.task_id || a.source_id }
        prices = projects.values.filter_map do |calls|
          next unless complete?(calls)
          searches = calls.count { |call| call.stage == "discovery" && call.purpose != "repair" }
          next if searches.zero?
          total = reprice(calls)
          total / searches if total
        end
        quote(prices)
      end
    end

    # Hold observed usage fixed. Compare only paired prices so missing calls
    # cannot create fictitious savings. Include failed, repaired and retried work.
    def compare(stage, model)
      current = settings.configuration(stage).fetch("model")
      rows = recent_calls.select { |call| call.stage == stage }
      pairs = rows.filter_map do |call|
        before = Pricing.reprice(call, current)
        after = Pricing.reprice(call, model)
        [ before, after ] if before && after
      end
      Comparison.new(stage, model, pairs.sum(&:first), pairs.sum(&:last), pairs.size, rows.size - pairs.size)
    end

    def astra_preview
      stages = models.select { |_stage, model| model == "gpt-6-astra" }.keys & %w[verify_shared_discovery discovery verify_discovery]
      stages.map { |stage| compare(stage, "gpt-6.3-astra") }.select { |row| row.included.positive? }.max_by(&:difference)
    end

    def typical_hold
      @typical_hold ||= @recent.where(stage: "minutes", model: models["minutes"], status: "succeeded").maximum(:reservation) if models["minutes"]
    end

    private

    def next_month_start = report.period.next_month.in_time_zone(report.zone)

    def schedule
      @organization.meetings.where(starts_at: report.today.in_time_zone(report.zone)..)
        .where.not(id: @recent.where.not(meeting_id: nil).select(:meeting_id)).order(:starts_at).includes(:meeting_body)
    end

    def visit(meeting)
      matching = samples.select { |prior, _| prior.meeting_body_id == meeting.meeting_body_id }
      same_body = matching.size >= 2
      Visit.new(meeting, quote((same_body ? matching : samples).values), same_body)
    end

    def recent_calls
      @recent_calls ||= @recent.where(created_at: (report.today - 89).in_time_zone(report.zone)..Time.current).to_a
    end

    def samples
      @samples ||= begin
        groups = @recent.where(project: false).where.not(meeting_id: nil).group_by(&:meeting_id)
        range = (report.period - 12.months).in_time_zone(report.zone)...report.today.in_time_zone(report.zone)
        meetings = @organization.meetings.where(id: groups.keys, starts_at: range)
        meetings.each_with_object({}) do |meeting, prices|
          calls = groups.fetch(meeting.id).select { |call| models.key?(call.stage) }
          next if calls.empty? || !complete?(calls)
          next if models.key?("minutes") && calls.none? { |call| call.workflow == "minutes" && call.status == "succeeded" }

          cost = reprice(calls)
          prices[meeting] = cost if cost
        end
      end
    end

    def complete?(calls)
      return false if calls.any? { |call| call.expense.nil? || call.status == "pending" }

      calls.group_by do |call|
        case call.workflow
        when "minutes" then :minutes
        when "history" then [ :history, call.task_id || call.source_id ]
        else [ call.workflow, call.source_id ]
        end
      end.values.all? do |group|
        last = group.max_by { |call| [ call.created_at, call.id ] }
        last.status == "succeeded" && (last.workflow != "history" || successful_runs.include?(last.source_id))
      end
    end

    def successful_runs
      @successful_runs ||= EndeavorHistoryRun.joins(:endeavor).where(endeavors: { organization_id: @organization.id },
        id: @recent.where(workflow: "history").select(:source_id), status: "succeeded").ids.to_set
    end

    def reprice(calls)
      costs = calls.map { |call| Pricing.reprice(call, models[call.stage]) }
      costs.sum unless costs.include?(nil)
    end

    def quote(amounts)
      return if amounts.size < 2

      Quote.new(*amounts.minmax, amounts.size)
    end
  end
end
