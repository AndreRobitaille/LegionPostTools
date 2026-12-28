module HistorySubmissions
  class Message
    class Unavailable < StandardError; end

    def initialize(delivery)
      @delivery = delivery
      @event = delivery.history_submission_event
      @submission = @event.history_submission
      @organization = @submission.organization
    end

    def obsolete?
      @delivery.kind == "question" && !@event.open_question?
    end

    def payload
      raise Unavailable, "Check the Post reply address." if reply_to.blank?

      MailDelivery.backend.history_payload(email: recipient, variables: variables)
    end

    private

    def recipient
      return @submission.email unless @delivery.kind == "commander"

      commander = Access.new(@organization).commanders.sole
      raise Unavailable, "Check the Commander's email address." unless URI::MailTo::EMAIL_REGEXP.match?(commander.email_address)

      commander.email_address
    rescue ActiveRecord::RecordNotFound, ActiveRecord::SoleRecordExceeded
      raise Unavailable, "Check the current Commander assignment and sign-in account."
    end

    def reply_to
      @reply_to ||= @organization.minutes_distribution_setting&.reply_to.presence || @organization.public_email
    end

    def variables
      urls = Rails.application.routes.url_helpers
      options = Rails.application.config.action_mailer.default_url_options
      common = { post_name: @organization.name, reply_to: }
      case @delivery.kind
      when "commander"
        common.merge(subject: "A History submission needs review",
          message: "There is new material for the Post’s history. Sign in to review it in Officer tools under Public website.",
          instruction: "Nothing has been published.", action_label: "Review History submissions",
          action_url: urls.admin_history_submissions_url(**options))
      when "receipt"
        raise Unavailable, "Check the public History website address." unless Links.origin

        common.merge(subject: "The Post received your History submission",
          message: "Thank you for contributing to the Post’s history. Your reference is #{@submission.reference}. Keep it for your records.",
          instruction: "A volunteer will review your submission and may email you with a question. Nothing has been published.",
          action_label: "Visit Post history", action_url: "#{Links.origin}/history")
      when "question"
        common.merge(subject: "A question about your History submission",
          message: "A Post volunteer has a question about reference #{@submission.reference}. Only you should use this private link.",
          instruction: "You can reply once within 14 days. You do not need a member account.",
          action_label: "Read the question and reply", action_url: urls.history_reply_url(**options, anchor: @event.reply_token))
      end
    end
  end
end
