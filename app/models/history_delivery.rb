class HistoryDelivery < ApplicationRecord
  belongs_to :history_submission_event

  LABELS = { "commander" => "Commander alert", "receipt" => "Contributor receipt", "question" => "Question link" }.freeze
  STATUSES = { "queued" => "Queued", "sent" => "Accepted by email service", "stopped" => "Check delivery", "cancelled" => "No longer needed" }.freeze
  RETRIES = [ 2.minutes, 10.minutes, 30.minutes, 1.hour, 3.hours, 6.hours ].freeze
  scope :due, -> { where(status: "queued", next_attempt_at: ..Time.current) }
  after_create_commit :enqueue

  def enqueue
    HistoryDeliveryJob.perform_later(id)
  rescue StandardError => error
    # The outbox is already committed. The recurring job picks this up again.
    Rails.logger.error("History email enqueue failed (#{error.class.name}).")
  end

  def deliver!
    payload = claim!
    return unless payload

    begin
      result = MailDelivery.backend.deliver_history(payload, idempotency_key:)
    rescue Loops::Client::RequestError => error
      return failed!("Email service rejected the request.", stop: error.status != 429 && error.status.to_i < 500)
    rescue StandardError => error
      Rails.logger.warn("History email attempt failed (#{error.class.name}).")
      return failed!("Could not confirm delivery.", stop: MailDelivery.backend.history_retry_window.zero?)
    end

    update!(status: "sent", provider_id: result["emailId"], delivered_at: Time.current, failure: nil)
  end

  def retry_delivery!
    with_lock do
      raise HistorySubmissions::Review::Invalid, "This email is no longer stopped." unless status == "stopped"

      update!(status: "queued", idempotency_key: SecureRandom.uuid, attempts: 0, next_attempt_at: Time.current,
        first_attempt_at: nil, message_digest: nil, failure: nil)
      ActiveRecord.after_all_transactions_commit { enqueue }
    end
  end

  private

  # Commit the key's first use and message identity before touching the provider.
  # A crashed worker leaves a short lease, never an unrecorded first attempt.
  def claim!
    with_lock do
      return unless status == "queued" && next_attempt_at <= Time.current

      message = HistorySubmissions::Message.new(self)
      if message.obsolete?
        update!(status: "cancelled", failure: nil)
        return
      end

      self.attempts += 1
      begin
        payload = message.payload
      rescue HistorySubmissions::Message::Unavailable => error
        return failed!(error.message)
      end
      digest = Digest::SHA256.hexdigest(JSON.generate(payload))
      if first_attempt_at && (first_attempt_at <= MailDelivery.backend.history_retry_window.ago || message_digest != digest)
        return failed!("The message changed or the safe retry time ended. Check the earlier attempt.", stop: true)
      end

      update!(first_attempt_at: first_attempt_at || Time.current, message_digest: digest, next_attempt_at: 5.minutes.from_now)
      payload
    end
  end

  def failed!(reason, stop: false)
    retry_in = RETRIES[attempts - 1] unless stop
    self.failure = reason
    if retry_in
      self.next_attempt_at = retry_in.from_now
    else
      self.status = "stopped"
    end
    save!
    nil
  end
end
