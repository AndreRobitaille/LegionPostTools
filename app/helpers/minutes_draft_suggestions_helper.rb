module MinutesDraftSuggestionsHelper
  ATTENDANCE_REVIEW_OPTIONS = [
    [ "Present", "present" ],
    [ "Absent", "absent" ],
    [ "Excused", "excused" ],
    [ "Not established", "not_recorded" ]
  ].freeze

  def minutes_suggestion_kind_label(suggestion)
    {
      "item_summary" => "Draft paragraph",
      "outcome" => "Motion or decision",
      "attendance" => "Attendance",
      "additional_item" => "Unplanned business",
      "endeavor_proposal" => suggestion.payload["endeavor_id"].present? ? "Suggested Endeavor link" : "Suggested new Endeavor"
    }.fetch(suggestion.kind)
  end

  def minutes_suggestion_target_label(suggestion)
    suggestion.minutes_item&.title ||
      suggestion.minutes_attendance_entry&.then { |entry| [ entry.office_name, entry.person_name ].compact.join(" — ") } ||
      suggestion.minutes_section&.title
  end

  def minutes_suggestion_proposal(suggestion)
    case suggestion.kind
    when "item_summary"
      suggestion.payload.fetch("body")
    when "outcome"
      [
        suggestion.payload.fetch("text"),
        suggestion.payload["vote_summary"]
      ].compact.join("\n")
    when "attendance"
      "Mark #{suggestion.payload.fetch('status').humanize.downcase}."
    when "additional_item"
      [
        suggestion.payload.fetch("title"),
        suggestion.payload.fetch("body")
      ].join("\n")
    when "endeavor_proposal"
      [ suggestion.payload.fetch("title"), suggestion.payload.fetch("body"), suggestion.payload.fetch("reason") ].join("\n\n")
    end
  end

  def minutes_suggestion_endeavor_label(suggestion)
    suggestion.payload["endeavor_title"] if suggestion.kind == "additional_item"
  end

  def minutes_suggestion_review_label(suggestion)
    if suggestion.kind == "endeavor_proposal"
      return "Linked" if suggestion.review_state == "used"
      return "Edited and linked" if suggestion.review_state == "edited"
    end
    {
      "unreviewed" => "Needs review",
      "used" => "Added",
      "edited" => "Edited and added",
      "discarded" => "Discarded"
    }.fetch(suggestion.review_state)
  end

  def minutes_suggestion_review_facts(suggestion)
    return suggestion.missing_facts unless suggestion.kind == "outcome"

    suggestion.missing_facts.reject do |fact|
      fact.match?(/\b(mover|seconder|made the motion|seconded)\b/i)
    end
  end

  def minutes_attendance_review_options = ATTENDANCE_REVIEW_OPTIONS

  def minutes_attendance_review_value(entry, suggestion)
    return "vacant" if entry.status == "vacant"
    return suggestion.payload.fetch("status") if suggestion&.unreviewed?

    entry.status
  end

  def minutes_attendance_source_label(suggestion)
    return unless suggestion&.unreviewed?

    range = format("L%04d", suggestion.source_start_line)
    range += "–L#{format('%04d', suggestion.source_end_line)}" if suggestion.source_end_line != suggestion.source_start_line
    "AI suggests #{suggestion.payload.fetch('status').humanize.downcase} · #{range}"
  end

  def minutes_draft_error_message(run)
    {
      "monthly_budget" => "The Post’s monthly AI allowance cannot cover this request. Ask an administrator to check the limit before retrying.",
      "ai_unpriced" => "An administrator needs to check AI charges before you can retry.",
      "ai_paused" => "An administrator has paused this AI workflow. You can continue manually.",
      "configuration" => "OpenAI is not configured for this installation. Continue manually or ask an administrator to check the encrypted credential.",
      "timeout" => "OpenAI did not finish in time. Retry the draft or continue manually.",
      "rate_limit" => "OpenAI is temporarily busy for this API project. Retry later or continue manually.",
      "invalid_output" => "The response could not be safely matched to this agenda and transcript. Nothing was applied.",
      "incomplete" => "OpenAI returned an incomplete draft. Nothing was applied.",
      "refusal" => "OpenAI did not return draft suggestions. Nothing was applied.",
      "source_unavailable" => "The transcript source is no longer available for drafting.",
      "draft_version_changed" => "The drafting instructions changed before this run started. Try again to create a draft with the current instructions.",
      "provider_error" => "OpenAI could not create the draft. Retry later or continue manually.",
      "queue_error" => "The background draft worker could not be started. Retry or continue manually.",
      "worker_error" => "The background draft stopped unexpectedly. Retry or continue manually."
    }.fetch(run.error_category, "The draft could not be created. Nothing was applied to the minutes.")
  end
end
