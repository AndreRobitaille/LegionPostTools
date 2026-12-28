require "test_helper"
require_relative "../support/history_submission_support"

class HistoryDeliveryJobTest < ActionDispatch::IntegrationTest
  include HistorySubmissionSupport
  include ActiveJob::TestHelper

  FakeHttp = Struct.new(:responses, :requests, :use_ssl, :open_timeout, :read_timeout) do
    def start
      yield self
    end

    def request(request)
      requests << request
      response = responses.shift
      raise response if response.is_a?(Exception)

      response
    end
  end

  setup do
    setup_history
    ActionMailer::Base.deliveries.clear
  end

  teardown { teardown_history }

  test "office alert and receipt go to different recipients only once even after reconciliation" do
    record = receive_history("photos")
    assert_equal 2, enqueued_jobs.size
    assert_equal record.deliveries.pluck(:id).sort, enqueued_jobs.map { |job| job.fetch(:args).sole }.sort
    @term.update!(ends_on: Organization.current_local_date - 1)
    @office.position_assignments.create!(person: @member.person, starts_on: Organization.current_local_date)
    @post.create_minutes_distribution_setting!(reply_to: "monitored@example.test")
    perform_enqueued_jobs
    HistoryDeliveryJob.perform_now
    record.deliveries.each { |delivery| HistoryDeliveryJob.perform_now(delivery.id) }
    emails = ActionMailer::Base.deliveries
    assert_equal 2, emails.size
    alert = emails.find { |email| email.to == [ @member.email_address ] }
    receipt = emails.find { |email| email.to == [ record.email ] }
    assert_includes alert.body.decoded, admin_history_submissions_path
    assert_not_includes alert.body.decoded, record.reference
    assert_includes receipt.body.decoded, record.reference
    emails.each do |email|
      assert_equal [ "monitored@example.test" ], email.reply_to
      assert_empty email.attachments
      [ record.email, record.full_name, record.phone, record.credit, record.details["evidence"], record.documents.sole.filename ].each do |secret|
        assert_not_includes email.body.decoded, secret
      end
    end
    assert_equal 2, record.deliveries.where(status: "sent").count
    assert_empty enqueued_jobs
  end

  test "a lost enqueue is recovered from the committed outbox and an absent Commander never falls back to an administrator" do
    @member.permission_grants.create!(capability: "manage_settings")
    @term.update!(ends_on: Organization.current_local_date - 1)
    with_stubbed_class_method(HistoryDeliveryJob, :perform_later, ->(*) { raise ActiveJob::EnqueueError }) do
      receive_history
    end
    assert_empty enqueued_jobs
    assert_enqueued_jobs 2 do
      HistoryDeliveryJob.perform_now
    end
    perform_enqueued_jobs
    assert_equal [ "private@example.test" ], ActionMailer::Base.deliveries.sole.to
    alert = HistoryDelivery.find_by!(kind: "commander")
    assert_equal "queued", alert.status
    assert_equal 1, alert.attempts
    assert_match(/Commander/, alert.failure)
    assert_no_enqueued_jobs { HistoryDeliveryJob.perform_now }
    @term.update!(ends_on: nil)
    travel 3.minutes
    perform_enqueued_jobs { HistoryDeliveryJob.perform_now }
    assert_equal [ @commander.email_address ], ActionMailer::Base.deliveries.last.to
    assert_equal "sent", alert.reload.status
    assert_equal 2, alert.attempts
  end

  test "overlapping Commander assignments stop a misdirected alert and disabled users cannot receive it" do
    record = receive_history
    @office.position_assignments.create!(person: @member.person, starts_on: Organization.current_local_date)
    alert = record.deliveries.find_by!(kind: "commander")
    alert.deliver!
    assert_empty ActionMailer::Base.deliveries
    assert_equal "queued", alert.reload.status
    @member.update!(disabled_at: Time.current)
    travel 3.minutes
    alert.deliver!
    assert_equal [ @commander.email_address ], ActionMailer::Base.deliveries.sole.to
  end

  test "Loops transport sends the configured transactional template, keeps the retry key and never joins a marketing list" do
    record = receive_history("fix")
    HistorySubmissions::Review.new(record, @reviewer).record!(operation: "question", version: record.lock_version, question: "What month?")
    question = record.current_question
    delivery = question.deliveries.sole
    failure = Timeout::Error.new("synthetic provider message with private content")
    fake_loops([ failure, api_response(200, success: true, emailId: "synthetic-provider-id") ]) do |http|
      delivery.deliver!
      assert_equal "queued", delivery.reload.status
      assert_not_includes delivery.failure, "private content"
      travel 3.minutes
      delivery.deliver!
      assert_equal "sent", delivery.reload.status
      assert_equal "synthetic-provider-id", delivery.provider_id
      assert_equal 2, http.requests.size
      assert_equal [ delivery.idempotency_key ], http.requests.map { |request| request["Idempotency-Key"] }.uniq
      assert_equal 1, http.requests.map(&:body).uniq.size
      request = http.requests.last
      assert_equal "/api/v1/transactional", request.path
      data = JSON.parse(request.body)
      assert_equal false, data["addToAudience"]
      assert_equal "synthetic-history-template", data["transactionalId"]
      assert_equal record.email, data["email"]
      variables = data.fetch("dataVariables")
      assert_equal %w[action_label action_url instruction message post_name reply_to subject], variables.keys.sort
      assert_equal @post.public_email, variables["reply_to"]
      link = URI(variables.fetch("action_url"))
      assert_nil link.query
      assert_equal history_reply_path, link.path
      assert_equal question, HistorySubmissionEvent.find_signed(link.fragment, purpose: :history_reply)
      [ record.full_name, record.details["before"], record.phone, question.body, @reviewer.person.full_name ].each do |private_value|
        assert_not_includes variables.to_json, private_value
      end
    end
  end

  test "a worker interruption leaves a claim and identical retries are bounded by the first provider attempt" do
    delivery = receive_history.deliveries.find_by!(kind: "receipt")
    interruption = Class.new(Exception)
    fake_loops([ interruption.new, Timeout::Error.new ]) do |http|
      assert_raises(interruption) { delivery.deliver! }
      first = delivery.reload.first_attempt_at
      assert first
      assert delivery.message_digest.present?
      assert_equal "queued", delivery.status
      travel 4.minutes
      delivery.deliver!
      assert_equal 1, http.requests.size
      travel 2.minutes
      delivery.deliver!
      assert_equal 2, http.requests.size
      assert_equal 1, http.requests.map(&:body).uniq.size
      assert_equal first, delivery.reload.first_attempt_at
      travel 23.hours
      delivery.deliver!
      assert_equal "stopped", delivery.reload.status
      assert_equal 2, http.requests.size
      assert_match(/safe retry time/, delivery.failure)
      assert_nil delivery.delivered_at
    end
  end

  test "a change of Commander after an unconfirmed send holds the old key until a verified retry" do
    record = receive_history
    delivery = record.deliveries.find_by!(kind: "commander")
    old_key = delivery.idempotency_key
    fake_loops([ Timeout::Error.new, api_response(200, success: true) ]) do |http|
      delivery.deliver!
      @term.update!(ends_on: Organization.current_local_date - 1)
      @office.position_assignments.create!(person: @member.person, starts_on: Organization.current_local_date)
      travel 3.minutes
      delivery.deliver!
      assert_equal "stopped", delivery.reload.status
      assert_equal 1, http.requests.size
      assert_equal @commander.email_address, JSON.parse(http.requests.first.body).fetch("email")
      HistorySubmissions::Review.new(record, @reviewer).record!(
        operation: "retry_delivery", version: record.lock_version, delivery_id: delivery.id, confirmed: "1")
      delivery.reload
      assert_nil delivery.first_attempt_at
      assert_nil delivery.message_digest
      assert_not_equal old_key, delivery.idempotency_key
      delivery.deliver!
      assert_equal "sent", delivery.reload.status
      assert_equal 2, http.requests.size
      assert_equal @member.email_address, JSON.parse(http.requests.last.body).fetch("email")
    end
  end

  test "a failed SMTP handoff has no provider retry key and must be checked first" do
    delivery = receive_history.deliveries.find_by!(kind: "commander")
    with_stubbed_class_method(HistoryMailer, :notice, ->(*) { raise IOError, "Synthetic SMTP uncertainty" }) do
      delivery.deliver!
    end
    assert_equal "stopped", delivery.reload.status
    assert_nil delivery.delivered_at
    travel 1.hour
    delivery.deliver!
    assert_empty ActionMailer::Base.deliveries
  end

  test "a duplicate provider response needs human review before a new attempt and a stale question is cancelled" do
    record = receive_history
    delivery = record.deliveries.find_by!(kind: "commander")
    previous_key = delivery.idempotency_key
    duplicate = api_response(409, success: false, message: "Request with idempotency key #{previous_key} has already been processed.")
    fake_loops([ duplicate ]) do |http|
      delivery.deliver!
      delivery.deliver!
      assert_equal "stopped", delivery.reload.status
      assert_nil delivery.delivered_at
      assert_equal 1, http.requests.size
      alert = JSON.parse(http.requests.sole.body)
      assert_equal @commander.email_address, alert["email"]
      assert_not_includes alert.to_json, record.email
      assert_not_includes alert.to_json, record.reference
    end
    sign_in_as(@reviewer)
    get admin_history_submissions_path
    assert_select ".history-warning", text: "Check email delivery"
    get admin_history_submission_path(record)
    assert_select "input[value=?]", "Retry email"
    fields = { operation: "retry_delivery", version: record.lock_version, delivery_id: delivery.id }
    patch admin_history_submission_path(record), params: { history_review: fields }
    assert_response :unprocessable_entity
    patch admin_history_submission_path(record), params: { history_review: fields.merge(confirmed: "1") }
    assert_redirected_to admin_history_submission_path(record)
    assert_equal "queued", delivery.reload.status
    assert_not_equal previous_key, delivery.idempotency_key
    assert_equal "retry_delivery", record.events.last.action

    review = HistorySubmissions::Review.new(record, @reviewer)
    review.record!(operation: "question", version: record.reload.lock_version, question: "What day?")
    question_delivery = record.current_question.deliveries.sole
    review.record!(operation: "accept", version: record.lock_version)
    question_delivery.deliver!
    assert_equal "cancelled", question_delivery.reload.status
    assert_empty ActionMailer::Base.deliveries
  end

  private

  def fake_loops(responses)
    backend = MailDelivery.backend
    api_key, template_id = ENV.values_at("LOOPS_API_KEY", "HISTORY_LOOPS_TEMPLATE_ID")
    ENV["LOOPS_API_KEY"] = "offline-only"
    ENV["HISTORY_LOOPS_TEMPLATE_ID"] = "synthetic-history-template"
    MailDelivery.backend = MailDelivery::LoopsBackend.new
    http = FakeHttp.new(responses, [])
    with_stubbed_class_method(Net::HTTP, :new, ->(*) { http }) { yield http }
  ensure
    MailDelivery.backend = backend
    ENV["LOOPS_API_KEY"] = api_key
    ENV["HISTORY_LOOPS_TEMPLATE_ID"] = template_id
  end

  def api_response(status, **body)
    Struct.new(:code, :body).new(status.to_s, body.to_json)
  end
end
