module Admin::HistorySubmissionsHelper
  def history_status(submission)
    style = case submission.status
    when "pending" then "tracking"
    when "published", "accepted" then "done"
    else "other"
    end
    tag.span(class: "st st--#{style}") do
      tag.span("", class: "st-dot") + HistorySubmission::STATUSES.fetch(submission.status)
    end
  end

  def history_event_label(event)
    case event.action
    when "received" then "Submission received"
    when "note" then "Private note"
    when "assign" then event.assigned_to ? "Assigned to #{event.assigned_to.person.full_name}" : "Assignment cleared"
    when "question" then "Question for the contributor"
    when "reply" then "Contributor’s reply"
    when "accept" then "Accepted for editorial handoff"
    when "decline" then "Declined"
    when "duplicate" then "Duplicate of"
    when "publish" then "Publication recorded"
    when "reopen" then "Reopened for review"
    when "retry_delivery" then "Email queued again"
    end
  end

  def history_review_form(operation, suffix: nil, &block)
    form_with url: admin_history_submission_path(@submission), method: :patch, scope: :history_review,
        namespace: [ operation, suffix ].compact.join("_"), class: "stacked-form history-form", data: { turbo: false } do |form|
      safe_join([
        form.hidden_field(:version, value: @submission.lock_version),
        form.hidden_field(:operation, value: operation),
        capture(form, &block)
      ])
    end
  end
end
