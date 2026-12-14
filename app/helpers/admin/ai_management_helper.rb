module Admin::AiManagementHelper
  def ai_range(quote)
    return "Not enough history" unless quote

    [ ai_money(quote.low), ai_money(quote.high) ].uniq.join(" – ")
  end

  def ai_model_name(id)
    id.to_s.sub(/\Agpt-/, "GPT ").sub(/-(astra|terra|sol)/) { |family| " #{family.delete_prefix('-').capitalize}" }
  end

  def ai_setting_options(stage, field)
    default = AiSetting.new.configuration(stage).fetch(field)
    selected = @settings.overrides.dig(stage, field).to_s
    values = field == "model" ? Ai::Pricing.selectable(stage) : AiSetting::EFFORTS
    label = field == "model" ? method(:ai_model_name) : :capitalize.to_proc
    choices = [ [ "#{label.call(default)} · Default", "" ] ]
    choices.concat(values.map { |value| [ label.call(value), value ] })
    options_for_select(choices, selected)
  end

  def ai_check_date(time)
    time&.in_time_zone(@organization.calendar_time_zone)&.strftime("%b %-d, %Y") || "Not checked yet"
  end

  def ai_connection_message
    case @connection
    when :missing then "Connect a key before using AI."
    when :unchecked then "Check the connection before your next meeting."
    when :failed then "The last connection check failed. Try again before replacing the key."
    when :stale then "The last check is over a week old. Check again before relying on it."
    when :listed
      return "OpenAI returned its model list. No AI workflows are active." if @models.empty?
      return "OpenAI lists all models in use." if @missing.empty?
      "OpenAI did not list a model needed for #{@missing.keys.map { |stage| AiSetting::STAGES[stage].downcase }.to_sentence}. Check access before using it."
    end
  end

  def ai_outlook
    return "Review charges before planning more work" if @report.unknown.positive?
    return "The monthly limit has been reached" if @forecast.remaining == 0
    return "AI work is paused" if @models.empty?
    return "Check AI access before the next meeting" if @connection.in?(%i[missing failed]) || @missing.any?
    return "No more meetings to estimate this month" if @forecast.upcoming.empty?
    return "We’re learning what your meetings cost" unless @forecast.month_end
    return "No spending limit is set" unless @settings.monthly_limit
    return "Meeting costs may exceed the limit" if @forecast.month_end.high > @settings.monthly_limit
    return "A draft may need more room to start" if @forecast.typical_hold && @forecast.typical_hold > @forecast.remaining
    "Scheduled meetings fit the estimated budget"
  end

  def ai_money(amount)
    return "Unknown" if amount.nil?
    return "< $0.01" if amount.positive? && amount < 0.005.to_d

    number_to_currency(amount)
  end

  def ai_month(date = @report.period) = date.strftime("%Y-%m")

  def ai_activity_path(**options)
    admin_ai_management_path(tab: "activity", month: ai_month, **options)
  end

  def ai_bar_width(amount, limit)
    return 0 unless limit.positive?

    (amount * 100 / limit).clamp(0, 100).round(2).to_f
  end

  def ai_status(entry)
    case entry.reason
    when "ai_paused" then "Workflow paused"
    when "meeting_reserve" then "Protected for meetings"
    when "ai_unpriced" then "Unpriced usage"
    when "monthly_budget" then "Insufficient allowance"
    else [ entry.status.humanize, entry.reason&.humanize ].compact.join(" · ")
    end
  end

  def ai_change_description(change)
    details = change.details
    case change.action
    when "monthly_limit"
      return "Monthly limit removed" unless details["amount"]
      "Monthly limit set to #{ai_money(details['amount'].to_d)} · #{ai_money(details['reserve'].to_d)} protected"
    when "offices" then "Offices responsible for access and billing updated"
    when "workflow" then "#{AiSetting::WORKFLOWS[details['workflow']]} settings saved · #{details['state']}"
    when "key_replace" then "OpenAI key replaced"
    when "key_remove" then "Post key removed"
    when "reconciliation" then "Confirmed #{ai_money(details['amount'].to_d)} for attempt ##{details['attempt_id']}"
    end
  end
end
