module Ai
  class Report
    PAGE_SIZE = 25
    FILTERS = { "attention" => "Needs attention", "failed" => "Failed", "declined" => "Stopped before sending",
      "expensive" => "$1 or more", "unknown" => "Awaiting cost" }.freeze
    attr_reader :period, :today, :attempts, :zone

    def initialize(organization, month)
      @zone = organization.calendar_time_zone
      @today = @zone.today
      @all = AiAttempt.where(organization:)
      @period = periods.find { |date| date.strftime("%Y-%m") == month } || @today.beginning_of_month
      @attempts = @all.where(period: @period)
    end

    def periods
      @periods ||= begin
        current = @today.beginning_of_month
        oldest = [ @all.minimum(:period) || current, current - 11.months ].min
        months = [ current ]
        months << months.last.prev_month while months.last > oldest
        months
      end
    end

    def current? = period == today.beginning_of_month
    def spent = @spent ||= attempts.sum(AiAttempt::EXPENSE)
    def confirmed = @confirmed ||= attempts.sum(:confirmed)
    def held = @held ||= attempts.unresolved.sum(:reservation)
    def unknown = @unknown ||= attempts.unresolved.where(reservation: nil).count
    def project_committed = @project_committed ||= attempts.dispatched.where(project: true).sum(AiAttempt::COMMITTED)
    def committed = spent + held
    def today_cost = attempts.where(created_at: zone.now.all_day).sum(AiAttempt::EXPENSE)
    def attention = filtered("attention").count

    def by_workflow
      attempts.dispatched.group(:workflow).pluck(:workflow, Arel.sql("COUNT(*)"), Arel.sql("SUM(total_tokens)"),
        Arel.sql("SUM(#{AiAttempt::EXPENSE})"), Arel.sql("COUNT(*) FILTER (WHERE #{AiAttempt::EXPENSE} IS NULL)"))
    end

    def filtered(filter, workflow = nil)
      scope = workflow.present? ? attempts.where(workflow:) : attempts
      failed = scope.where(status: "failed").or(scope.where(workflow: "history", source_id: EndeavorHistoryRun.where(status: "failed").select(:id)))
      case filter
      when "failed" then failed
      when "declined" then scope.where(status: filter)
      when "unknown" then scope.unresolved
      when "expensive" then scope.where("#{AiAttempt::EXPENSE} >= 1")
      when "attention" then failed.or(scope.where(status: "declined")).or(scope.unresolved)
      else scope
      end
    end
  end
end
