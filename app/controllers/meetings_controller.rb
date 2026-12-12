class MeetingsController < ApplicationController
  include CalendarTimeZone
  include MemberCalendarDownload

  before_action :require_authentication
  before_action :set_organization

  def index
    meetings = meetings_with_documents
    @upcoming_meetings = meetings.upcoming.to_a
    @next_meeting = @upcoming_meetings.shift
    @past_meetings_by_year = meetings.past.group_by do |meeting|
      meeting.starts_at.in_time_zone.year
    end
  end

  def show
    raise ActiveRecord::RecordNotFound if params[:preview] == "public"

    @meeting = meetings_with_documents.find(params[:id])
    @published_agenda = @meeting.dated_agenda if @meeting.dated_agenda&.published?
    @member_minutes = @meeting.minutes if @meeting.minutes&.member_visible?
    respond_with_calendar_entry(@meeting)
  end

  private

  def set_organization
    @organization = Organization.first!
  end

  def meetings_with_documents
    # Let member_revision select any earlier attestation needed during corrections.
    # Preloading every historical revision would also load every document body.
    @organization.meetings.preload(:dated_agenda,
      minutes: { membership_approval: :minutes_revision, current_revision: :attestation })
  end
end
