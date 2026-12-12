require "test_helper"

class Admin::MeetingMinutesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @organization = Organization.create!(
      name: "Robert E. Burns Post 165",
      unit_type: "american_legion_post",
      default_location_name: "Legion Hall",
      timezone: "America/Chicago"
    )
    Installation.singleton.update!(setup_completed_at: Time.current)
    @body = @organization.meeting_bodies.create!(name: "Membership", slug: "membership")
    @meeting = create_meeting!(
      organization: @organization,
      meeting_body: @body,
      starts_at: 1.day.ago,
      title: "August Membership"
    )
    @manager = create_user_with("manage_minutes")
  end

  test "minutes managers can create the scaffold and open the workspace" do
    sign_in_as(@manager)

    assert_difference -> { MeetingMinutes.count }, 1 do
      post admin_meeting_minutes_path(@meeting)
    end

    assert_redirected_to admin_meeting_minutes_path(@meeting)
    follow_redirect!
    assert_response :success
    assert_select ".minutes-status-card h2", text: "Draft"
    assert_select ".minutes-section h3", text: "Meeting record"
    assert_select "a[href='#{new_admin_meeting_transcript_path(@meeting)}']", text: "Add transcript"
  end

  test "internal record viewers may read but not create minutes" do
    viewer = create_user_with("view_internal_records")
    minutes = MeetingMinutes.create_from_meeting!(meeting: @meeting)
    sign_in_as(viewer)

    get admin_meeting_minutes_path(@meeting)
    assert_response :success
    assert_select "a", text: "Add transcript", count: 0

    other_meeting = create_meeting!(organization: @organization, meeting_body: @body, starts_at: 2.days.ago)
    post admin_meeting_minutes_path(other_meeting)
    assert_redirected_to root_path
    assert_not other_meeting.reload.minutes
    assert minutes.persisted?
  end

  test "minutes show the transcript summary without loading its text or loading items for a heading edit" do
    MeetingMinutes.create_from_meeting!(meeting: @meeting)
    MeetingTranscripts::Create.new(meeting: @meeting, created_by: @manager, pasted_text: "Restricted source words",
      retention_policy: "delete_after_acceptance").call
    sign_in_as(@manager)

    assert_no_queries_match(/"meeting_transcripts"\.\*/) { get admin_meeting_minutes_path(@meeting) }
    assert_response :success
    assert_select ".minutes-workflow-tool", text: /Restricted source ready.*23 Bytes/m
    assert_select "a[href='#{admin_meeting_transcript_path(@meeting)}']", text: "Review transcript"
    assert_not_includes response.body, "Restricted source words"

    assert_no_queries_match(/FROM "(minutes_sections|minutes_items|meeting_transcripts)"/) do
      get edit_admin_meeting_minutes_path(@meeting)
    end
    assert_response :success
    assert_select "input[name='meeting_minutes[title]'][value=?]", @meeting.title
  end

  test "current Commander and Adjutant duties can read but not edit minutes" do
    MeetingMinutes.create_from_meeting!(meeting: @meeting)

    { "Commander" => "approve_minutes", "Adjutant" => "attest_minutes" }.each_with_index do |(title_name, capability), index|
      officer = create_user_with
      title = @organization.position_titles.create!(name: title_name, display_order: index + 1)
      title.position_capability_grants.create!(capability:)
      title.position_assignments.create!(person: officer.person, starts_on: Organization.current_local_date)
      sign_in_as(officer)

      get admin_meeting_minutes_path(@meeting)
      assert_response :success

      get edit_admin_meeting_minutes_path(@meeting)
      assert_redirected_to root_path
    end
  end

  test "authorized officers can open the current draft as an inline PDF" do
    minutes = MeetingMinutes.create_from_meeting!(meeting: @meeting)
    sign_in_as(@manager)
    rendered_minutes = nil
    renderer = lambda do |minutes:|
      rendered_minutes = minutes
      "%PDF-1.7\ndraft minutes"
    end

    with_stubbed_class_method(MeetingMinutesPdf, :render, renderer) do
      get print_admin_meeting_minutes_path(@meeting)
    end

    assert_response :success
    assert_equal "application/pdf", response.media_type
    assert_match(/inline/, response.headers.fetch("Content-Disposition"))
    assert_match(/draft-minutes\.pdf/, response.headers.fetch("Content-Disposition"))
    assert_equal minutes, rendered_minutes
  end

  test "unrelated users cannot open the workspace" do
    MeetingMinutes.create_from_meeting!(meeting: @meeting)

    get admin_meeting_minutes_path(@meeting)
    assert_redirected_to new_session_path

    sign_in_as(create_user_with)
    get admin_meeting_minutes_path(@meeting)
    assert_redirected_to root_path
  end

  test "future meetings cannot begin minutes" do
    future = create_meeting!(organization: @organization, meeting_body: @body, starts_at: 1.day.from_now)
    sign_in_as(@manager)

    assert_no_difference -> { MeetingMinutes.count } do
      post admin_meeting_minutes_path(future)
    end

    assert_redirected_to admin_meeting_path(future)
    assert_match(/must be in the past/, flash[:alert])
  end

  test "Commander sees the handoff action and begins one-use confirmation" do
    @manager.permission_grants.create!(capability: "approve_minutes")
    minutes = MeetingMinutes.create_from_meeting!(meeting: @meeting)
    session_record = sign_in_as(@manager)

    get admin_meeting_minutes_path(@meeting)
    assert_response :success
    assert_select "form[action='#{admin_meeting_minutes_approval_path(@meeting)}'] button", text: "Email me a code"
    assert_select ".minutes-progress", text: /Draft.*Attested.*Approved and locked/m

    get new_admin_meeting_minutes_approval_path(@meeting)
    assert_redirected_to admin_meeting_minutes_path(@meeting)

    assert_difference -> { OfficialActionConfirmation.count }, 1 do
      post admin_meeting_minutes_approval_path(@meeting), params: { reviewed_digest: minutes.digest_for("approve"), reviewed_version: minutes.lock_version }
    end
    confirmation = OfficialActionConfirmation.last
    assert_redirected_to admin_meeting_minutes_path(@meeting, confirmation_id: confirmation.id, anchor: "minutes-signing")
    assert_equal minutes, confirmation.meeting_minutes
    assert_equal @manager, confirmation.user
    assert_equal session_record, confirmation.session
    assert_equal "approve", confirmation.action
  end

  test "Adjutant can edit the Commander handoff before attestation" do
    @manager.permission_grants.create!(capability: "attest_minutes")
    commander = create_user_with("approve_minutes")
    minutes = MeetingMinutes.create_from_meeting!(meeting: @meeting)
    minutes.approve_with_confirmation!(confirmation: OfficialActionConfirmation.record_external!(
      minutes:, user: commander, action: "approve", evidence_note: "Synthetic handoff."
    ))
    sign_in_as(@manager)

    get edit_admin_meeting_minutes_path(@meeting)
    assert_response :success
    patch admin_meeting_minutes_path(@meeting), params: { meeting_minutes: { title: "Adjutant reviewed heading", lock_version: minutes.lock_version } }
    assert_redirected_to admin_meeting_minutes_path(@meeting)
    assert_equal "Adjutant reviewed heading", minutes.reload.title
    assert_not_equal minutes.title, minutes.current_revision.payload.fetch("title")
    get admin_meeting_minutes_path(@meeting)
    assert_select ".minutes-status-card h2", text: "Ready for Adjutant review"
    assert_select "h3", text: "Attest and share with members"
    assert_select "form[action=?]", admin_meeting_minutes_approval_path(@meeting), count: 0
  end

  test "unresolved attendance is explained rather than hiding the next step" do
    @manager.permission_grants.create!(capability: "attest_minutes")
    minutes = MeetingMinutes.create_from_meeting!(meeting: @meeting)
    minutes.attendance_entries.create!(office_name: "Commander", person_name: "Test Officer", status: "not_recorded", position: 1)
    sign_in_as(@manager)

    get admin_meeting_minutes_path(@meeting)

    assert_response :success
    assert_select ".minutes-review-needed", text: /Finish review before attestation.*attendance recorded/m
    assert_select "a", text: "Record attendance"
    assert_select "h3", text: "Attest and share with members", count: 0
  end

  private

  def create_user_with(*capabilities)
    person = Person.create!(first_name: "Minutes", last_name: SecureRandom.hex(3))
    user = User.create!(person: person, email_address: "minutes-#{SecureRandom.hex(4)}@example.com", email_verified_at: Time.current)
    capabilities.each { |capability| PermissionGrant.create!(user: user, capability: capability) }
    user
  end
end
