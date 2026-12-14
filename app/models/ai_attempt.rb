class AiAttempt < ApplicationRecord
  belongs_to :organization
  USAGE = %w[input_tokens output_tokens cached_input_tokens cache_write_tokens reasoning_tokens total_tokens].freeze
  EXPENSE = "COALESCE(confirmed, estimated)".freeze
  COMMITTED = "COALESCE(confirmed, estimated, reservation)".freeze

  class Declined < StandardError; end

  scope :dispatched, -> { where.not(status: "declined") }
  scope :unresolved, -> { dispatched.where(confirmed: nil, estimated: nil) }

  def self.reserve!(organization:, input_bound:, output_bound:, **attributes)
    organization.with_lock do
      settings = AiSetting.for(organization)
      entry = new(**attributes, organization:, period: organization.calendar_time_zone.today.beginning_of_month,
        status: "pending", rates: Ai::Pricing.rates(attributes.fetch(:model)))
      # Upper bound text by bytes plus framing. Allow the higher write rate for every input token.
      input = input_bound + 2_048
      entry.reservation = Ai::Pricing.estimate(entry.rates, input:, output: output_bound, write: input)
      if (reason = entry.decline_reason(settings))
        entry.assign_attributes(status: "declined", reason:, reservation: nil)
      end
      entry.save!
      entry
    end
  end

  def check!
    raise Declined, reason if status == "declined"
    self
  end

  def self.draft(run)
    find_by(workflow: "minutes", source_id: run.id)
  end

  def decline_reason(settings)
    return "ai_paused" if settings.paused.include?(workflow) || !settings.installed?(workflow)
    return unless settings.monthly_limit

    month = self.class.where(organization_id:, period:).dispatched
    return "ai_unpriced" if reservation.nil? || month.unresolved.where(reservation: nil).exists?
    return "monthly_budget" if reservation + month.sum(COMMITTED) > settings.monthly_limit
    if project? && settings.meeting_reserve.positive? && reservation + month.where(project: true).sum(COMMITTED) > settings.project_limit
      "meeting_reserve"
    end
  end

  def record!(metadata, status:, reason: nil)
    with_lock do
      return unless self.status == "pending"

      assign_usage(metadata)
      self.status = status
      self.reason = reason
      save!
    end
  end

  def assign_usage(metadata)
    values = metadata.stringify_keys
    assign_attributes(values.slice(*USAGE).compact)
    self.request_id ||= values["provider_request_id"] || values["request_id"]
    self.response_id ||= values["provider_response_id"] || values["response_id"]
    self.estimated = Ai::Pricing.estimate(rates, input: input_tokens, output: output_tokens,
      cached: cached_input_tokens, write: cache_write_tokens)
  end

  def expense = confirmed || estimated
  def held
    reservation unless expense || status == "declined"
  end
end
