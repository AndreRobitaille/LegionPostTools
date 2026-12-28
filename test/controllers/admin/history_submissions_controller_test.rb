require "test_helper"
require_relative "../../support/history_submission_support"

class Admin::HistorySubmissionsControllerTest < ActionDispatch::IntegrationTest
  include HistorySubmissionSupport

  setup do
    setup_history
    @record = receive_history("photos")
    @document = @record.documents.sole
  end
  teardown { teardown_history }

  test "signing in from the alert returns to the queue and rechecks the current office" do
    alert = @record.deliveries.find_by!(kind: "commander")
    destination = HistorySubmissions::Message.new(alert).payload.fetch(:variables).fetch(:action_url)
    assert_equal admin_history_submissions_path, URI(destination).request_uri

    [ true, false ].each do |still_commander|
      reset!
      get URI(destination).request_uri
      assert_redirected_to new_session_path
      link = MagicLink.create_for!(@commander)
      @term.update!(ends_on: Organization.current_local_date - 1) unless still_commander
      post magic_link_session_path, params: { token: link.token }
      assert_redirected_to admin_history_submissions_path
      follow_redirect!
      if still_commander
        assert_response :ok
        assert_select "a[href=?]", admin_history_submission_path(@record), text: /Needs review/
      else
        assert_response :forbidden
        assert_not_includes response.body, @record.reference
      end
    end
  end

  test "the actual office and an explicit reviewer can find and open the private record" do
    @office.update!(name: "Presiding officer")
    [ @commander, @reviewer ].each do |user|
      sign_in_as(user)
      get root_path
      assert_select "aside.history-notice", text: /1 open History submission/
      assert_select "a[href=?]", admin_history_submissions_path, text: "Review History submissions"
      assert_not_includes response.body, @record.full_name
      get officer_tools_path
      assert_response :success
      assert_select "#officer-public-website", text: "Public website"
      assert_select "a[href=?]", admin_history_submissions_path, text: /History submissions/
      assert_select "a[href=?]", admin_website_publications_path, count: 0
      get admin_history_submissions_path
      assert_select "a[href=?]", admin_history_submission_path(@record), text: /Needs review/
      assert_not_includes response.body, @record.email
      assert_equal "no-store", response.headers["Cache-Control"]
      get admin_history_submission_path(@record)
      assert_response :success
      assert_equal "no-store", response.headers["Cache-Control"]
      assert_equal "no-referrer", response.headers["Referrer-Policy"]
      assert_select ".history-contact", text: /Alex Contributor/
      assert_select ".history-contact", text: /private@example.test/
      assert_select ".history-contact", text: /555-0104/
      assert_select "dd", text: "Anonymous"
      assert_select "article", text: /Band rehearsing/
      assert_select "article", text: /Concert committee/
      get document_path
      assert_equal history_image, response.body.b
      assert_equal "application/octet-stream", response.media_type
      assert_match(/attachment/, response.headers["Content-Disposition"])
      assert_not_includes response.headers["Content-Disposition"], @document.filename
      assert_equal "no-store", response.headers["Cache-Control"]
      assert_equal "nosniff", response.headers["X-Content-Type-Options"]
      assert_equal "sandbox", response.headers["Content-Security-Policy"]
    end
  end

  test "sign in alone, settings, membership, publishing and a personal approval grant confer no review or download" do
    get document_path
    assert_redirected_to new_session_path
    sign_in_as(@member)
    [ nil, "manage_settings", "manage_people", "publish_public_content", "approve_minutes" ].each do |capability|
      @member.permission_grants.create!(capability:) if capability
      get root_path
      assert_select "aside.history-notice", count: 0
      get officer_tools_path
      assert_select "a[href=?]", admin_history_submissions_path, count: 0 if response.successful?
      [ admin_history_submissions_path, admin_history_submission_path(@record), document_path ].each do |path|
        get path
        assert_response :forbidden
        assert_not_includes response.body, @record.email
      end
      review("accept")
      assert_response :forbidden
    end
    assert_equal "pending", @record.reload.status
    assert_equal 1, @record.events.count
  end

  test "reviewer assignment is not a grant and office turnover ends access even in the same session" do
    sign_in_as(@commander)
    review("assign", assigned_to_id: @member.id)
    assert_response :unprocessable_entity
    assert_nil @record.reload.assigned_to
    review("assign", assigned_to_id: @reviewer.id)
    assert_redirected_to admin_history_submission_path(@record)
    assert_equal @reviewer, @record.reload.assigned_to
    assert_equal @commander, @record.events.last.actor
    assert_equal @reviewer, @record.events.last.assigned_to
    @term.update!(ends_on: Organization.current_local_date - 1)
    get document_path
    assert_response :forbidden
    review("accept")
    assert_response :forbidden
    sign_in_as(@reviewer)
    get admin_history_submission_path(@record)
    assert_response :success
    @grant.destroy!
    get document_path
    assert_response :forbidden
    review("accept")
    assert_response :forbidden
    assert_equal "pending", @record.reload.status
    @office.position_assignments.create!(person: @member.person, starts_on: Organization.current_local_date)
    sign_in_as(@member)
    get admin_history_submission_path(@record)
    assert_select ".history-warning", text: /no longer has access/
    review("assign", assigned_to_id: @member.id)
    assert_equal @member, @record.reload.assigned_to
    @member.update!(disabled_at: Time.current)
    get document_path
    assert_redirected_to new_session_path
  end

  test "expired or unrelated Post duties never confer permission and current reviewer offices follow local dates" do
    travel_to Time.utc(2027, 1, 5, 2) do
      other = Organization.create!(name: "Other Post", timezone: "UTC", unit_type: "american_legion_post")
      office = other.position_titles.create!(name: "Commander", display_order: 1)
      office.position_capability_grants.create!(capability: "approve_minutes")
      office.position_assignments.create!(person: @member.person, starts_on: Date.new(2027, 1, 1))
      sign_in_as(@member)
      get document_path
      assert_response :forbidden
      historian = @post.position_titles.create!(name: "Historian", display_order: 2)
      historian.position_capability_grants.create!(capability: "review_history_submissions")
      today = Date.new(2027, 1, 4)
      historian.position_assignments.create!(person: @member.person, starts_on: today, ends_on: today)
      get document_path
      assert_response :success
      get document_admin_history_submission_path(receive_history, document_id: @document.id)
      assert_response :not_found
      historian.update!(active: false)
      get document_path
      assert_response :forbidden
      historian.update!(active: true)
      travel 5.hours
      get document_path
      assert_response :forbidden
    end
  end

  test "a private note prevents stale decisions and acceptance never mutates the public website" do
    sign_in_as(@reviewer)
    previous = @record.lock_version
    original_details = @record.details
    review("note", note: "Call the historian <script>never()</script>")
    follow_redirect!
    assert_select "li", text: /Call the historian/
    assert_not_includes response.body, "<script>never()"
    review("decline", version: previous, reason: "Outdated")
    follow_redirect!
    assert_select "[role=alert]", text: /submission changed/
    assert_equal "pending", @record.reload.status
    assert_no_difference "WebsitePublication.count" do
      review("publish", published_url: "https://harbor.example.test/history/harbor")
      assert_response :unprocessable_entity
      review("accept")
      follow_redirect!
      assert_select "[role=status]", text: /website editor/
      assert_equal "accepted", @record.reload.status
      review("publish", published_url: "https://wrong.example.test/history/harbor")
      assert_response :unprocessable_entity
      assert_nil @record.reload.published_url
      review("publish", published_url: "https://harbor.example.test/history/explore#see-concert")
      assert_equal "published", @record.reload.status
      get admin_history_submissions_path(filter: "closed")
      assert_select "a[href=?]", admin_history_submission_path(@record), text: /Published/
      get root_path
      assert_select ".history-notice", count: 0
      review("decline", reason: "No re-opening")
      assert_response :unprocessable_entity
      review("reopen", reason: "A second source surfaced")
      assert_equal "pending", @record.reload.status
      assert_nil @record.published_url
    end
    assert_equal original_details, @record.details
    assert_equal %w[received note accept publish reopen], @record.events.pluck(:action)
    assert_equal "https://harbor.example.test/history/explore#see-concert", @record.events.find_by!(action: "publish").body
  end

  test "duplicate and decline preserve reasons and relate only to a different original" do
    sign_in_as(@reviewer)
    original = receive_history("fix")
    review("duplicate", reference: @record.reference)
    assert_response :unprocessable_entity
    review("duplicate", reference: original.reference.downcase)
    follow_redirect!
    assert_select "a[href=?]", admin_history_submission_path(original), text: /Original/
    assert_equal original, @record.reload.duplicate_of
    review("reopen", reason: " ")
    assert_response :unprocessable_entity
    review("reopen", reason: "Actually a second account")
    assert_nil @record.reload.duplicate_of
    review("decline", reason: "")
    assert_response :unprocessable_entity
    review("decline", reason: "Rights could not be confirmed.")
    assert_equal "declined", @record.reload.status
    assert_equal "Rights could not be confirmed.", @record.events.last.body
    assert_equal @reviewer, @record.events.last.actor
    assert_equal original.reference, @record.events.find_by!(action: "duplicate").body
    assert_equal "pending", original.reload.status
  end

  private

  def document_path
    document_admin_history_submission_path(@record, document_id: @document.id)
  end

  def review(operation, version: @record.reload.lock_version, **fields)
    patch admin_history_submission_path(@record), params: { history_review: fields.merge(operation:, version:) }
  end
end
