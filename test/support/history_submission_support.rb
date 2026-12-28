module HistorySubmissionSupport
  def setup_history
    @previous_origin = ENV["HISTORY_PUBLIC_ORIGIN"]
    @previous_token = ENV["HISTORY_INTAKE_TOKEN"]
    ENV["HISTORY_PUBLIC_ORIGIN"] = "https://harbor.example.test"
    ENV["HISTORY_INTAKE_TOKEN"] = SecureRandom.hex(32)
    @post = Organization.create!(name: "Harbor Post", unit_type: "american_legion_post", timezone: "America/Chicago",
      public_email: "office@example.test")
    Installation.singleton.update!(setup_completed_at: Time.current)
    @commander = history_user("Casey")
    @reviewer = history_user("Robin")
    @member = history_user("Jamie")
    @office = @post.position_titles.create!(name: "Commander", display_order: 1)
    @office.position_capability_grants.create!(capability: "approve_minutes")
    @term = @office.position_assignments.create!(person: @commander.person, starts_on: Organization.current_local_date - 7)
    @grant = @reviewer.permission_grants.create!(capability: "review_history_submissions")
  end

  def teardown_history
    ENV["HISTORY_PUBLIC_ORIGIN"] = @previous_origin
    ENV["HISTORY_INTAKE_TOKEN"] = @previous_token
  end

  def history_user(name)
    User.create!(person: Person.create!(first_name: name, last_name: "Example"), email_address: "#{name.downcase}@example.test")
  end

  def history_payload(kind = "story", **overrides)
    shared = { request_id: SecureRandom.uuid, kind:, full_name: "Alex Contributor", email: "private@example.test",
      phone: "555-0104", credit: "Anonymous", permission: true, complete: true, basis: "witness",
      evidence: "I helped the band rehearse on the stage." }
    occasion = { when: "Summer 1968", where: "Harbor Hall", people: "The band", post: "The Post hosted the concert." }
    target = { target_title: "Summer concert", target_url: "https://harbor.example.test/history/explore#see-concert" }
    specific = case kind
    when "photos" then occasion.merge(attachments: [ history_metadata ])
    when "story" then occasion.merge(account: "I set up the chairs for the rehearsal.")
    when "identify" then target.merge(who: "Terry Example", spot: "Second from the left in front")
    when "fix" then target.merge(before: "Summer 1967", change: "The concert was in June 1968.")
    end
    shared.merge(specific).merge(overrides)
  end

  def history_metadata
    { caption: "Band rehearsing before the concert", origin: "A family album", license: "own", rights: "Concert committee" }
  end

  def history_image(format = ".png")
    Vips::Image.black(10, 8).new_from_image([ 10, 40, 75 ]).write_to_buffer(format)
  end

  def receive_history(kind = "story", **overrides)
    payload = history_payload(kind, **overrides)
    files = []
    if kind == "photos"
      tempfile = Tempfile.new([ "stage", ".png" ], binmode: true)
      tempfile.write(history_image)
      tempfile.rewind
      files << ActionDispatch::Http::UploadedFile.new(tempfile:, filename: "rehearsal.png", type: "image/png")
    end
    HistorySubmissions::Intake.new("payload" => payload.to_json, "files" => files).receive!(@post)
    HistorySubmission.find_by!(request_id: payload.fetch(:request_id))
  ensure
    tempfile&.close!
  end
end
