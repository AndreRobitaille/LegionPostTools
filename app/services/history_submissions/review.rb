module HistorySubmissions
  class Review
    class Forbidden < StandardError; end
    class Conflict < StandardError; end
    class Invalid < StandardError; end

    def initialize(submission, actor)
      @submission = submission
      @actor = actor
      @access = Access.new(submission.organization)
    end

    def record!(fields)
      @body = @assigned_to = nil
      @fields = fields
      @operation = @fields[:operation]
      HistorySubmission.transaction do
        # Serialize duplicate links before locking either record, so simultaneous
        # cross-references cannot make two submissions duplicates of each other.
        @submission.organization.lock! if @operation == "duplicate"
        @submission.lock!
        raise Forbidden unless @access.allowed?(@actor)
        raise Conflict unless @fields[:version].to_s == @submission.lock_version.to_s

        apply!
        @submission.changed? ? @submission.save! : @submission.touch
        event = @submission.events.create!(action: @operation, actor: @actor, body: @body, assigned_to: @assigned_to)
        event.notify!("question") if @operation == "question"
      end
    end

    private

    def apply!
      case @operation
      when "note"
        @body = text!(:note, "Enter a private note.")
      when "assign"
        assign!
      when "question"
        require_review!
        @body = text!(:question, "Enter the question the contributor should see.")
        @submission.status = "waiting"
      when "accept"
        require_review!
        @submission.status = "accepted"
      when "decline"
        require_review!
        @body = text!(:reason, "Explain why the Post is declining this submission.")
        @submission.status = "declined"
      when "duplicate"
        require_review!
        duplicate!
      when "publish"
        raise Invalid, "Accept this submission for handoff first." unless @submission.status == "accepted"

        @body = @fields[:published_url].to_s.strip
        raise Invalid, "Enter the full address of the published History item." unless Links.item?(@body)

        @submission.assign_attributes(status: "published", published_url: @body)
      when "reopen"
        raise Invalid, "This submission is already in review." if @submission.status.in?(%w[pending waiting])

        @body = text!(:reason, "Explain why the Post needs another review.")
        @submission.assign_attributes(status: "pending", duplicate_of: nil, published_url: nil)
      when "retry_delivery"
        retry_delivery!
      else
        raise Invalid, "Choose a review action."
      end
    end

    def require_review!
      raise Invalid, "Reopen the submission before changing the decision." unless @submission.status.in?(%w[pending waiting])
    end

    def text!(name, message)
      value = @fields[name].to_s.strip
      raise Invalid, message if value.blank? || value.include?("\0")
      raise Invalid, "Keep this under 4,000 characters." if value.length > 4_000

      value
    end

    def assign!
      raise Invalid, "Reopen the submission to assign a reviewer." unless @submission.open?

      if @fields[:assigned_to_id].present?
        @assigned_to = @access.reviewers.find_by(id: @fields[:assigned_to_id])
        raise Invalid, "Choose a current History reviewer." unless @assigned_to
      end
      raise Invalid, "Choose a different reviewer." if @assigned_to == @submission.assigned_to

      @submission.assigned_to = @assigned_to
    end

    def duplicate!
      @body = @fields[:reference].to_s.strip.upcase
      other = HistorySubmission.find_by(organization_id: @submission.organization_id, reference: @body)
      if !other || other == @submission || other.status == "duplicate" || HistorySubmission.exists?(duplicate_of: @submission)
        raise Invalid, "Enter the reference of a different original submission."
      end

      @submission.assign_attributes(status: "duplicate", duplicate_of: other)
    end

    def retry_delivery!
      delivery = @submission.deliveries.find_by(id: @fields[:delivery_id])
      raise Invalid, "Check that the email was not sent before retrying." unless delivery && @fields[:confirmed] == "1"

      @body = HistoryDelivery::LABELS.fetch(delivery.kind)
      delivery.retry_delivery!
    end
  end
end
