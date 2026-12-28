module MailDelivery
  class ActionMailerBackend
    # SMTP cannot deduplicate an unconfirmed handoff.
    def history_retry_window
      0.seconds
    end

    def history_payload(email:, variables:)
      { email:, variables: }
    end

    def deliver_history(payload, idempotency_key:)
      HistoryMailer.notice(payload.fetch(:email), payload.fetch(:variables)).deliver_now
      {}
    end

    def deliver_magic_link(user:, login_url:, login_code:)
      MagicLinksMailer.login(user, login_url, login_code).deliver_later
    end
  end
end
