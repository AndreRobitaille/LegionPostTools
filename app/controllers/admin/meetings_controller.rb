module Admin
  class MeetingsController < ApplicationController
    before_action :require_meeting_records_access, only: %i[index show]
    before_action -> { require_capability("manage_agendas") }, except: %i[index show]
    before_action :set_organization
    before_action :set_meeting, only: %i[show edit update destroy create_agenda]
    before_action :set_form_collections, only: %i[new create edit update]

    def index
      @can_manage_agendas = current_user.can?("manage_agendas")
      @can_manage_minutes = current_user.can?("manage_minutes")
      @can_read_minutes = helpers.internal_minutes_access?

      meetings = @organization.meetings.preload(:meeting_body, :dated_agenda)
      if @can_read_minutes
        meetings = meetings.preload(minutes: :lifecycle_events)
        @transcript_meeting_ids = @organization.meeting_transcripts.pluck(:meeting_id).to_set
      end

      @upcoming_meetings = meetings.upcoming.to_a
      @past_meetings = meetings.past.to_a
    end

    def show; end

    def new
      first_body = @organization.meeting_bodies.order(:name).first
      @meeting = @organization.meetings.new(
        meeting_body: first_body,
        starts_at: default_starts_at,
        location_name: first_body&.effective_location_name,
        location_address: first_body&.effective_location_address
      )
    end

    def create
      @meeting = @organization.meetings.new(meeting_params)
      @meeting.website_calendar_actor = current_user
      if @meeting.save
        redirect_to admin_meeting_path(@meeting), notice: "Meeting created."
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit; end

    def update
      @meeting.website_calendar_actor = current_user
      if @meeting.update_with_agenda_sync(meeting_params)
        redirect_to admin_meeting_path(@meeting), notice: "Meeting details saved."
      else
        render :edit, status: :unprocessable_entity
      end
    rescue ActiveRecord::StaleObjectError
      redirect_to edit_admin_meeting_path(@meeting), alert: "This meeting was changed by someone else. Review the latest version before saving."
    end

    def destroy
      unless @meeting.empty_record?
        return redirect_to admin_meeting_path(@meeting), alert: "Remove the meeting's agenda before deleting the meeting."
      end

      @meeting.website_calendar_actor = current_user
      @meeting.destroy!
      redirect_to admin_meetings_path, notice: "Meeting deleted.", status: :see_other
    rescue ActiveRecord::DeleteRestrictionError, ActiveRecord::RecordNotDestroyed
      redirect_to admin_meeting_path(@meeting), alert: "This meeting has historical records and cannot be deleted."
    end

    def create_agenda
      if @meeting.dated_agenda
        return redirect_to edit_admin_dated_agenda_path(@meeting.dated_agenda)
      end

      agenda = DatedAgenda.create_from_template!(meeting: @meeting)
      redirect_to edit_admin_dated_agenda_path(agenda), notice: "Agenda prepared from the meeting type."
    rescue ActiveRecord::RecordInvalid => error
      message = error.record.errors.full_messages.to_sentence.presence || "Choose a meeting type before preparing the agenda."
      redirect_to edit_admin_meeting_path(@meeting), alert: message
    end

    private

    def require_meeting_records_access
      require_any_capability("manage_agendas", "manage_minutes", "view_internal_records")
    end

    def set_organization
      @organization = Organization.first!
    end

    def set_meeting
      @meeting = @organization.meetings.find(params[:id])
    end

    def set_form_collections
      @meeting_bodies = @organization.meeting_bodies.order(:name)
      @meeting_types = @organization.meeting_types.active.ordered
      @meeting_body_locations = @meeting_bodies.to_h do |body|
        [ body.id, { name: body.effective_location_name, address: body.effective_location_address } ]
      end
    end

    def meeting_params
      permitted = params.require(:meeting).permit(
        :calendar_category, :meeting_body_id,
        :meeting_type_id,
        :starts_at,
        :starts_at_date,
        :starts_at_time,
        :title,
        :location_name,
        :location_address,
        :lock_version, :cancelled, *WebsiteCalendarEntry::FIELDS
      )

      if permitted.key?(:starts_at_date)
        permitted[:starts_at] = helpers.combine_legion_datetime(
          permitted.delete(:starts_at_date),
          permitted.delete(:starts_at_time)
        )
      end

      permitted
    end

    def default_starts_at
      Time.zone.now.change(hour: 19, min: 0) + 1.week
    end
  end
end
