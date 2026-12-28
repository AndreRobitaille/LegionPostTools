require "test_helper"
require_relative "../support/history_submission_support"

class HistoryIntakesControllerTest < ActionDispatch::IntegrationTest
  include HistorySubmissionSupport
  include ActiveJob::TestHelper

  setup { setup_history }
  teardown { teardown_history }

  test "only the intake bearer admits multipart POST and grants no feed or human access" do
    token, reader = WebsiteAccessToken.issue!(organization: @post, actor: @commander, name: "Synthetic reader")
    sign_in_as(@commander)
    [ nil, "wrong", reader ].each do |credential|
      submit(history_payload, token: credential)
      assert_response :unauthorized
      assert_equal "no-store", response.headers["Cache-Control"]
    end
    assert_nil token.reload.last_used_at
    get history_submissions_intake_path
    assert_response :method_not_allowed
    raw = ENV.delete("HISTORY_INTAKE_TOKEN")
    submit(history_payload, token: raw)
    assert_response :service_unavailable
    ENV["HISTORY_INTAKE_TOKEN"] = reader
    submit(history_payload, token: reader)
    assert_response :service_unavailable
    ENV["HISTORY_INTAKE_TOKEN"] = raw
    get "/public/v1/officers", headers: { Authorization: "Bearer #{raw}" }
    assert_response :unauthorized
    reset!
    get admin_history_submissions_path, headers: { Authorization: "Bearer #{raw}" }
    assert_redirected_to new_session_path
    assert_empty HistorySubmission.all
  end

  test "authenticated validation checks the real evidence without any outbox or file writes" do
    assert_no_enqueued_jobs do
      submit(history_payload("photos"), files: [ png ], validate: "1")
      assert_response :success
      assert_equal({ "valid" => true }, response.parsed_body)
      assert_nil response.headers["Set-Cookie"]
      submit(history_payload("photos"), files: [ png.merge(bytes: "<html>not an image</html>") ], validate: "1")
      assert_response :unprocessable_entity
      submit(history_payload, validate: "true")
      assert_response :unprocessable_entity
    end
    [ HistorySubmission, HistorySubmissionEvent, HistoryDocument, HistoryDelivery ].each { |type| assert_empty type.all }
  end

  test "a release probe cannot persist or send mail if the validation header is lost" do
    payload = history_payload("photos", email: "probe@EXAMPLE.invalid")
    assert_no_enqueued_jobs do
      submit(payload, files: [ png ], validate: "1")
      assert_response :ok
      assert_equal({ "valid" => true }, response.parsed_body)
      submit(payload, files: [ png ])
      assert_response :unprocessable_entity
      assert_equal [ "email" ], response.parsed_body.fetch("errors").keys
    end
    [ HistorySubmission, HistoryDocument, HistorySubmissionEvent, HistoryDelivery ].each { |type| assert_empty type.all }
  end

  test "same request and file bytes replay exactly once while changed inputs conflict" do
    metadata = [ history_metadata, history_metadata.merge(caption: "Band concert program", license: "grant", rights: "Written permission from the printer") ]
    payload = history_payload("photos", attachments: metadata, basis: "scan")
    files = [ png, { name: "program.pdf", type: "application/pdf", bytes: "%PDF-1.7\nsynthetic program\n%%EOF\n" } ]
    assert_enqueued_jobs 2, only: HistoryDeliveryJob do
      submit(payload, files:)
      assert_response :created
    end
    assert_equal "no-store", response.headers["Cache-Control"]
    assert_equal [ "reference" ], response.parsed_body.keys
    assert_match(/\AH-[0-9A-F]{12}\z/, response.parsed_body["reference"])
    record = HistorySubmission.find_by!(reference: response.parsed_body["reference"])
    assert_equal payload[:full_name], record.full_name
    assert_equal payload[:email], record.email
    assert_equal "Anonymous", record.credit
    assert_equal "pending", record.status
    assert_equal [ "received" ], record.events.pluck(:action)
    assert_equal %w[commander receipt], record.deliveries.pluck(:kind).sort
    assert_equal [ 1, 2 ], record.documents.pluck(:position)
    record.documents.each_with_index do |document, i|
      assert_equal files[i][:bytes].b, document.download
      assert_equal metadata[i].stringify_keys, document.attributes.slice("origin", "caption", "license", "rights")
    end
    assert_empty ActiveStorage::Blob.all
    assert_no_enqueued_jobs do
      submit(payload.to_a.reverse.to_h, files:)
      assert_response :ok
      assert_equal({ "reference" => record.reference }, response.parsed_body)
      submit(payload.merge(credit: "Another credit"), files:)
      assert_response :conflict
      submit(payload, files: [ png, files.last.merge(bytes: "%PDF-1.7\nDifferent\n%%EOF") ])
      assert_response :conflict
    end
    assert_equal 1, HistorySubmission.count
    assert_equal 2, HistoryDocument.count
    assert_equal 2, HistoryDelivery.count
    assert_empty WebsitePublication.all
  end

  test "all non-photo types retain answers with optional phone and no membership" do
    %w[story fix identify].each do |kind|
      payload = history_payload(kind).except(:phone)
      assert_no_difference [ "User.count", "Person.count" ] do
        submit(payload)
      end
      assert_response :created
      record = HistorySubmission.find_by!(request_id: payload[:request_id])
      assert_nil record.phone
      assert_equal payload.except(:kind, :email, :full_name, :credit, :request_id).stringify_keys, record.details
    end
    assert_equal 6, HistoryDelivery.count
  end

  test "invalid shapes, contact, permission, target or missing explanations cannot enter review" do
    invalid = [ "[1]", "null", "{", '{"kind":"story","kind":"fix"}', "x" * (256.kilobytes + 1),
      history_payload("fix", before: "same", change: "same"), history_payload("identify", spot: " "),
      history_payload("photos"), history_payload(basis: "scan"), history_payload(when: "a long time ago") ]
    [ { full_name: "Anonymous" }, { email: "bad@example" }, { email: "a@example.org\ncc: b@example.org" }, { phone: 5 },
      { credit: "" }, { evidence: [] }, { permission: "true" }, { permission: false }, { complete: false },
      { follow_up: false }, { request_id: "not-a-real-uuid" }, { account: "x" * 4_001 }, { basis: "unknown" },
      { attachments: nil }, { account: "with\u0000null" }, { kind: "invalid" } ].each { |change| invalid << history_payload.merge(change) }
    [ "/history/explore#see-item", "http://harbor.example.test/history/item", "https://harbor.example.test.evil.test/history/item",
      "https://harbor.example.test@evil.test/history/item", "https://harbor.example.test/history/../account", "https://harbor.example.test/history",
      "https://harbor.example.test/history/explore", "https://harbor.example.test/history/item?name=private",
      "https://harbor.example.test/historywrong", "javascript:void(0)" ].each { |url| invalid << history_payload("fix", target_url: url) }
    invalid.each do |data|
      submit(data)
      assert_response :unprocessable_entity
      assert response.parsed_body["errors"].present?
      assert_not_includes response.body, "private@example.test"
    end
    assert_empty HistorySubmission.all
    assert_empty HistoryDelivery.all
  end

  test "files require paired captions, types, permissions, sensible sizes and sources" do
    [ {}, { caption: " " }, { license: "missing" }, { origin: nil }, { rights: false }, { other: "bad" } ].each do |change|
      item = change.empty? ? {} : history_metadata.merge(change)
      submit(history_payload("photos", attachments: [ item ]), files: [ png ])
      assert_response :unprocessable_entity
    end
    [ png.merge(bytes: ""), png.merge(type: "image/jpeg"), png.merge(name: "name.html"), png.merge(bytes: "plain text") ].each do |file|
      submit(history_payload("photos"), files: [ file ])
      assert_response :unprocessable_entity
    end
    submit(history_payload("photos"), files: [ png, png ])
    assert_response :unprocessable_entity
    submit(history_payload("photos", attachments: [ history_metadata, history_metadata ]), files: [ png, png ])
    assert_response :unprocessable_entity
    submit(history_payload("photos", attachments: [ history_metadata ] * 6), files: [ png ] * 6)
    assert_response :unprocessable_entity
    assert_empty HistoryDocument.all
    assert_empty HistorySubmission.all
  end

  test "byte limits include the whole request and individual and combined attachment sizes" do
    gate = HistoryIntakeGate.new(->(_) { raise "Oversized request reached Rails" })
    status, = gate.call("PATH_INFO" => HistoryIntakeGate::PATH, "REQUEST_METHOD" => "POST",
      "CONTENT_TYPE" => "multipart/form-data; boundary=x", "CONTENT_LENGTH" => (32.megabytes + 1).to_s,
      "HTTP_AUTHORIZATION" => "Bearer #{ENV.fetch('HISTORY_INTAKE_TOKEN')}")
    assert_equal 422, status

    Tempfile.create([ "size", ".png" ]) do |file|
      file.binmode
      file.write(history_image)
      file.truncate(15.megabytes + 1)
      upload = ActionDispatch::Http::UploadedFile.new(tempfile: file, filename: "stage.png", type: "image/png")
      assert_raises(HistorySubmissions::Intake::Invalid) do
        HistorySubmissions::Intake.new("payload" => history_payload("photos").to_json, "files" => [ upload ])
      end
      file.truncate(11.megabytes)
      items = 3.times.map { |n| history_metadata.merge(caption: "The band on day #{n + 1}") }
      assert_raises(HistorySubmissions::Intake::Invalid) do
        HistorySubmissions::Intake.new("payload" => history_payload("photos", attachments: items).to_json, "files" => [ upload ] * 3)
      end
    end
  end

  test "request parameters and private forms are filtered and validation cannot fall through to a create" do
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
    sensitive = { payload: "words", files: [ "filename" ], history_review: { question: "private" },
      history_reply: { token: "private", answer: "private" }, authorization: "credential" }
    assert_equal [ "[FILTERED]" ], filter.filter(sensitive).values.uniq
    ENV.delete("HISTORY_PUBLIC_ORIGIN")
    submit(history_payload)
    assert_response :service_unavailable
    assert_empty HistorySubmission.all
  end

  test "a storage interruption rolls back both the evidence and all notification work and permits retry" do
    service = ActiveStorage::Blob.service
    upload = service.method(:upload)
    keys = []
    interrupted = lambda do |key, io|
      keys << key
      upload.call(key, io)
      raise IOError, "interrupted" if keys.size == 2
    end
    payload = history_payload("photos", attachments: [ history_metadata, history_metadata.merge(caption: "Another photo") ])
    with_stubbed_class_method(service, :upload, interrupted) { submit(payload, files: [ png, png ]) }
    assert_response :service_unavailable
    assert_equal 2, keys.size
    keys.each { |key| assert_not service.exist?(key) }
    assert_empty HistorySubmission.all
    assert_empty HistoryDelivery.all
    assert_no_enqueued_jobs
    submit(payload, files: [ png, png ])
    assert_response :created
    assert_equal 2, HistoryDocument.count
  end

  private

  def png
    { bytes: history_image, name: "stage.png", type: "image/png" }
  end

  def submit(data, files: [], token: ENV.fetch("HISTORY_INTAKE_TOKEN"), validate: nil)
    boundary = "history-#{SecureRandom.hex(12)}"
    body = "--#{boundary}\r\nContent-Disposition: form-data; name=\"payload\"\r\n\r\n".b
    body << (data.is_a?(String) ? data : data.to_json).b << "\r\n"
    files.each do |file|
      body << "--#{boundary}\r\nContent-Disposition: form-data; name=\"files[]\"; filename=\"#{file[:name]}\"\r\n"
      body << "Content-Type: #{file[:type]}\r\n\r\n" << file[:bytes].b << "\r\n"
    end
    body << "--#{boundary}--\r\n"
    post history_submissions_intake_path, params: body, headers: {
      "Content-Type" => "multipart/form-data; boundary=#{boundary}", "Accept" => "application/json",
      "Authorization" => token && "Bearer #{token}", "History-Validation-Only" => validate
    }.compact
  end
end
