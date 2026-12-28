module HistorySubmissions
  class Access
    REVIEW = "review_history_submissions"
    COMMANDER = "approve_minutes"

    def initialize(organization)
      @organization = organization
    end

    def commanders
      enabled.where(person_id: occupants(COMMANDER))
    end

    def reviewers
      personal = PermissionGrant.where(capability: REVIEW).select(:user_id)
      enabled.where(person_id: occupants(COMMANDER, REVIEW)).or(enabled.where(id: personal))
    end

    def allowed?(user)
      user.present? && reviewers.exists?(id: user.id)
    end

    private

    def enabled
      User.where(disabled_at: nil)
    end

    def occupants(*duties)
      today = @organization.calendar_time_zone.today
      PositionAssignment.joins(position_title: :position_capability_grants)
        .where(position_titles: { organization_id: @organization.id, active: true })
        .where(position_capability_grants: { capability: duties })
        .where(starts_on: ..today)
        .where("position_assignments.ends_on IS NULL OR position_assignments.ends_on >= ?", today)
        .select(:person_id)
    end
  end
end
