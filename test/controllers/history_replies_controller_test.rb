require "test_helper"
require_relative "../support/history_submission_support"

class HistoryRepliesControllerTest < ActionDispatch::IntegrationTest
  include HistorySubmissionSupport

  setup do
    setup_history
    @record = receive_history("fix")
    @review = HistorySubmissions::Review.new(@record, @reviewer)
    decide("note", note: "This is a private note.")
    decide("question", question: "Which page shows the date?")
    @question = @record.current_question
    @token = @question.reply_token
  end
  teardown { teardown_history }

  test "a contributor can read one question twice and answer once without receiving account or review access" do
    get history_reply_path
    assert_response :success
    assert_not_includes response.body, @question.body
    2.times do
      post open_history_reply_path, params: { history_reply: { token: "https://example.test/history/reply##{@token}" } }
      assert_response :success
      assert_equal "no-store", response.headers["Cache-Control"]
      assert_equal "no-referrer", response.headers["Referrer-Policy"]
      assert_includes response.body, @question.body
      [ @record.full_name, @record.email, @record.phone, @record.details["evidence"], "private note", @reviewer.person.full_name ].each do |private_value|
        assert_not_includes response.body, private_value
      end
    end
    post history_reply_path, params: { history_reply: { token: @token, answer: " " } }
    assert_response :unprocessable_entity
    assert_equal "waiting", @record.reload.status
    assert_difference "HistoryDelivery.count", 1 do
      post history_reply_path, params: { history_reply: { token: @token, answer: "The program shows it on page two." } }
      assert_redirected_to received_history_reply_path
      follow_redirect!
      assert_response :success
      assert_includes response.body, @record.reference
    end
    assert_equal "pending", @record.reload.status
    assert_equal "commander", @record.events.last.deliveries.sole.kind
    assert_equal "The program shows it on page two.", @record.events.last.body
    assert_nil @record.events.last.actor
    assert_unavailable(@token)
    get admin_history_submission_path(@record)
    assert_redirected_to new_session_path
    sign_in_as(@reviewer)
    get admin_history_submission_path(@record)
    assert_select ".history-events", text: /page two/
    assert_select ".history-events", text: /private note/
  end

  test "superseded, unrelated, tampered and closed question links cannot read or change any answer" do
    post open_history_reply_path, params: { history_reply: "not a form" }
    assert_response :gone
    post history_reply_path, params: { history_reply: { token: @token, answer: [ "not plain text" ] } }
    assert_response :unprocessable_entity
    assert_unavailable("#{@token}a")
    assert_unavailable(@question.signed_id(purpose: :other))
    assert_unavailable(@record.events.first.signed_id(purpose: :history_reply))
    decide("question", question: "Please confirm the printed year.")
    assert_unavailable(@token)
    latest = @record.current_question
    decide("accept")
    assert_unavailable(latest.reply_token)
    assert_equal "accepted", @record.reload.status
    assert_nil @record.events.last.body, "An acceptance must not copy the previous private correspondence."
  end

  test "the link expires even while waiting and a reviewer can ask again" do
    travel 15.days
    assert_unavailable(@token)
    assert_equal "waiting", @record.reload.status
    decide("question", question: "Can you check the page again?")
    post open_history_reply_path, params: { history_reply: { token: @record.current_question.reply_token } }
    assert_response :success
    assert_includes response.body, "check the page again"
  end

  private

  def decide(operation, **fields)
    @review.record!(fields.merge(operation:, version: @record.reload.lock_version))
  end

  def assert_unavailable(token)
    assert_no_difference "HistorySubmissionEvent.count" do
      post open_history_reply_path, params: { history_reply: { token: } }
      assert_response :gone
      assert_not_includes response.body, @question.body
      post history_reply_path, params: { history_reply: { token:, answer: "Late reply" } }
      assert_response :gone
    end
  end
end
