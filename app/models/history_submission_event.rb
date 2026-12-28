class HistorySubmissionEvent < ApplicationRecord
  belongs_to :history_submission
  belongs_to :actor, class_name: "User", optional: true
  belongs_to :assigned_to, class_name: "User", optional: true
  has_many :deliveries, class_name: "HistoryDelivery", dependent: :restrict_with_exception

  def notify!(kind)
    deliveries.create!(kind:, next_attempt_at: Time.current)
  end

  def reply_token
    signed_id(purpose: :history_reply, expires_at: created_at + 14.days)
  end

  def open_question?
    action == "question" && created_at + 14.days > Time.current && history_submission.current_question == self
  end

  def readonly?
    persisted?
  end
end
