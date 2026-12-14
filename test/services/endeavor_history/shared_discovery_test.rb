require "test_helper"
require_relative "../../support/shared_endeavor_history_provider"

class EndeavorHistorySharedDiscoveryTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper


  setup do
    @settings = ENV.to_h.slice("ENDEAVOR_HISTORY_ENABLED", "ENDEAVOR_HISTORY_SHARED_DISCOVERY_ENABLED", "ENDEAVOR_HISTORY_DAILY_TOKEN_BUDGET")
    ENV["ENDEAVOR_HISTORY_ENABLED"] = "1"
    ENV["ENDEAVOR_HISTORY_SHARED_DISCOVERY_ENABLED"] = "1"
    @organization = Organization.create!(name: "Synthetic Post", unit_type: "american_legion_post", timezone: "America/Chicago")
    @body = @organization.meeting_bodies.create!(name: "Membership", slug: "membership")
    @manager = User.create!(person: Person.create!(first_name: "Test", last_name: "Officer"), email_address: "shared-history@example.test")
    %w[manage_agendas manage_minutes approve_minutes attest_minutes].each { |capability| @manager.permission_grants.create!(capability: capability) }
    @show = @organization.endeavors.create!(title: "Car Show", created_by: @manager)
    @picnic = @organization.endeavors.create!(title: "Picnic", created_by: @manager)
    @completed = @organization.endeavors.create!(title: "Previous Picnic", status: "completed", completed_at: 1.day.ago,
      completed_by: @manager, created_by: @manager)
    @unrelated = @organization.endeavors.create!(title: "Newsletter", created_by: @manager)
    @withdrawn = @organization.endeavors.create!(title: "Withdrawn", history_withdrawn: true, created_by: @manager)
    @minutes = minutes("First meeting", 2.days.ago)
    @revision = attest(@minutes)
    @provider = SharedEndeavorHistoryTestProvider.new
    clear_enqueued_jobs
  end

  teardown do
    %w[ENDEAVOR_HISTORY_ENABLED ENDEAVOR_HISTORY_SHARED_DISCOVERY_ENABLED ENDEAVOR_HISTORY_DAILY_TOKEN_BUDGET].each do |key|
      ENV[key] = @settings[key]
    end
  end

  test "shared reuse follows the shared verifier when individual settings differ" do
    settings = AiSetting.create!(organization: @organization, overrides: {
      "verify_discovery" => { "model" => "gpt-6-astra", "reasoning" => "high" }
    })
    run = process(@show)
    result = EndeavorHistoryDiscovery.sole.result
    reuse = EndeavorHistory::Reuse.new(run)
    assert_equal result, reuse.verified("shared_discovery", result.input)
    settings.update!(overrides: { "verify_shared_discovery" => { "reasoning" => "high" } })
    assert_nil reuse.verified("shared_discovery", result.input)
  end

  test "one shared pair publishes linked and untagged active histories with negative coverage" do
    original = @revision.reload.attributes
    runs = [ @show, @picnic, @unrelated ].map { |endeavor| process(endeavor) }
    assert_equal [ "succeeded" ] * 3, runs.map(&:status)
    assert_equal %w[shared_discovery verify_shared_discovery summary verify_summary summary verify_summary], stages
    assert_equal 60, runs.sum(&:tokens), "Shared usage must be charged exactly once"
    assert_equal 1, EndeavorHistoryDiscovery.count
    shared = EndeavorHistoryDiscovery.first.result
    assert_equal [ @show.id, @picnic.id, @unrelated.id ], shared.candidate["endeavors"].pluck("endeavor_id")
    negative = shared.candidate["endeavors"].last["items"]
    assert negative.all? { |item| item["relevance"] == "no_match" && item["facts"].empty? }
    assert negative.flat_map { |item| item["outcomes"] }.all? { |outcome| outcome["relevant"] == false }
    assert_empty runs.last.edition.payload["overview"]
    assert_equal [ @revision.id ], runs.last.edition.manifest["revisions"].pluck("id")
    assert_equal original, @revision.reload.attributes
    assert_nil @minutes.sections.first.items.find_by!(title: "Finance report").endeavor_id
    assert_empty @withdrawn.history_runs
    assert_empty @completed.history_runs
    assert_nil EndeavorHistory::Requests.latest(@completed)
    assert_includes shared.input.fetch("catalog").map(&:first), @completed.id
    assert_not_includes shared.input.fetch("endeavors").pluck("id"), @completed.id
    runs.first(2).each do |run|
      history = EndeavorHistory::Presenter.new(run.endeavor.reload)
      assert_includes history.overview.to_json, "$100"
      assert_not_includes EndeavorHistory::Serialization.member(run.endeavor).to_json, "UNRELATED_CANARY"
      link = run.edition.source_links.first
      assert history.source(revision_id: link.minutes_revision_id, record_key: link.record_key, unit_ids: link.source_ids)[:items].any?
      if run.id != shared.endeavor_history_run_id
        assert run.endeavor.history_events.where(action: "reused").any? { |event| event.metadata["shared_result_id"] == shared.id }
      end
    end
  end

  test "manual and AI-confirmed links become the same primary evidence only after attestation" do
    draft = minutes("Confirmed link meeting", 1.day.ago)
    section = draft.sections.first
    manual = section.items.create!(title: "Car Show", position: 4, behavior_type: "business_item", body: "Volunteers staffed the gate.")
    assisted = section.items.create!(title: "Car Show update", position: 5, behavior_type: "business_item", body: "Volunteers counted tickets.")
    MeetingTranscripts::Create.new(meeting: draft.meeting, created_by: @manager, retention_policy: "delete_after_acceptance",
      pasted_text: "Car Show volunteers counted tickets.").call
    suggestion_run = MinutesDrafting::Generate.prepare(minutes: draft, requester: @manager)
    suggestion_run.update!(status: "succeeded", completed_at: Time.current)
    proposal = suggestion_run.suggestions.create!(kind: "endeavor_proposal", minutes_item: assisted,
      payload: { "title" => @show.title, "reason" => "The report describes the show.", "endeavor_id" => @show.id },
      source_start_line: 1, source_end_line: 1, confidence: "high", missing_facts: [])

    assert_no_enqueued_jobs(only: [ EndeavorHistoryRefreshJob, EndeavorHistoryJob ]) do
      MinutesEndeavors::Confirm.call(item: manual, reviewer: @manager,
        attributes: { endeavor_action: "link", endeavor_id: @show.id, lock_version: manual.lock_version })
      MinutesDrafting::ReviewSuggestion.call(suggestion: proposal, reviewer: @manager, action: "use",
        edits: { endeavor_action: "link", endeavor_id: @show.id, lock_version: assisted.lock_version })
    end
    assert_equal "used", proposal.reload.review_state
    assert_nil draft.reload.member_revision

    revision = attest(draft)
    assert_equal "succeeded", process(@show).status
    input = @provider.calls.find { |stage, payload| stage == "shared_discovery" && payload.dig("source", "revision_id") == revision.id }.last
    links = input.fetch("source").fetch("items").to_h { |item| item.values_at("key", "primary_endeavor_id") }
    assert_equal [ @show.id, @show.id ], links.values_at(manual.record_key, assisted.record_key)
  end

  test "negative matches still receive independent verification and failed verification blocks every consumer" do
    @provider.alter = lambda do |stage, _input, data|
      if stage == "verify_shared_discovery"
        data.replace("valid" => false, "issues" => [ { "message" => "Missed an untagged mention.", "source_ids" => [] } ])
      end
    end
    owner = process(@show)
    assert_equal "verification_failed", owner.error_category
    assert_equal %w[shared_discovery verify_shared_discovery shared_discovery verify_shared_discovery], stages
    assert_equal({ "scope" => "whole_batch", "items" => 3, "targets" => 3 }, owner.steps.third.fetch("repair"))
    before = @provider.calls.size
    assert_equal "shared_discovery_failed", process(@picnic).error_category
    assert_equal "shared_discovery_failed", process(@unrelated).error_category
    assert_equal before, @provider.calls.size
    assert_empty EndeavorHistoryEdition.all

    @provider.alter = nil
    @provider.calls.clear
    later = attest(minutes("Later meeting", 1.day.ago))
    [ @show, @picnic, @unrelated ].each do |endeavor|
      run = process(endeavor)
      assert_equal "succeeded", run.status
      assert_equal [ later.id ], run.edition.manifest.fetch("revisions").pluck("id")
    end
    assert_equal [ later.id ], @provider.calls.filter_map { |_stage, input| input.dig("source", "revision_id") }.uniq
    assert_equal 1, stages.count("shared_discovery")
    assert_not_includes stages, "discovery"
  end

  test "a localized rejection in a 12-item 10-target batch repairs just its cell and verifies the complete merge" do
    7.times { |index| @organization.endeavors.create!(title: "Independent project #{index + 1}", created_by: @manager) }
    meeting_minutes = minutes("Synthetic localized repair meeting", 1.day.ago)
    9.times do |index|
      meeting_minutes.sections.first.items.create!(title: "Routine #{index + 1}", position: index + 4, behavior_type: "report_slot")
    end
    revision = attest(meeting_minutes)
    key = meeting_minutes.items.find_by!(title: "Finance report").record_key
    candidates = []
    @provider.alter = lambda do |stage, input, data|
      next unless input.dig("source", "revision_id") == revision.id

      case stage
      when "shared_discovery"
        next if input.key?("repair_findings")

        entry_for(data, @show.id, key).fetch("facts").first["text"] = "Incorrect allocation amount."
      when "verify_shared_discovery"
        candidates << input.fetch("candidate")
        fact = entry_for(candidates.last, @show.id, key).fetch("facts").first
        data.replace(localized_finance_issue(@show.id, key, fact.fetch("source_ids"))) if fact.fetch("text").include?("Incorrect")
      end
    end

    producer = process(@show)
    assert_equal "succeeded", producer.status
    calls = @provider.calls.select { |stage, input| stage.include?("shared_discovery") && input.dig("source", "revision_id") == revision.id }
    assert_equal %w[shared_discovery verify_shared_discovery shared_discovery verify_shared_discovery], calls.map(&:first)
    original, _, repair, final_check = calls.map(&:last)
    assert_equal [ 12, 10 ], [ original.dig("source", "items").size, original.fetch("endeavors").size ]
    assert_equal [ key ], repair.dig("source", "items").pluck("key")
    assert_equal [ @show.id ], repair.fetch("endeavors").pluck("id")
    assert_equal original.fetch("source"), final_check.fetch("source")
    assert_equal original.fetch("endeavors"), final_check.fetch("endeavors")
    assert_equal [ { "scope" => "localized", "items" => 1, "targets" => 1 }, { "scope" => "localized", "items" => 12, "targets" => 10 } ],
      producer.steps.filter_map { |step| step["repair"] }
    before, after = candidates
    before.fetch("endeavors").each do |target|
      target.fetch("items").each do |entry|
        id = target.fetch("endeavor_id")
        item_key = entry.fetch("key")
        if [ id, item_key ] == [ @show.id, key ]
          assert_includes entry_for(after, id, item_key).fetch("facts").first.fetch("text"), "$100"
        else
          assert_equal JSON.generate(entry), JSON.generate(entry_for(after, id, item_key))
        end
      end
    end
    before_follower = stages.count("shared_discovery")
    assert_equal "succeeded", process(@picnic).status
    assert_equal before_follower, stages.count("shared_discovery")
  end

  test "a localized patch with a bogus citation cannot publish" do
    key = @minutes.items.find_by!(title: "Finance report").record_key
    @provider.alter = lambda do |stage, input, data|
      if stage == "verify_shared_discovery"
        cites = entry_for(input.fetch("candidate"), @show.id, key).fetch("facts").first.fetch("source_ids")
        data.replace(localized_finance_issue(@show.id, key, cites))
      elsif stage == "shared_discovery" && input.key?("repair_findings")
        entry_for(data, @show.id, key).fetch("facts").first["source_ids"] = [ "made-up-source-id" ]
      end
    end

    owner = process(@show)
    assert_equal "invalid_citation", owner.error_category
    assert_equal %w[shared_discovery verify_shared_discovery shared_discovery], stages
    assert_empty EndeavorHistoryEdition.all
    assert_equal "shared_discovery_failed", process(@picnic).error_category
    assert_equal 2, stages.count("shared_discovery")
  end

  test "a localized patch that omits an outcome cannot publish" do
    key = @minutes.items.find_by!(title: "Finance report").record_key
    @provider.alter = lambda do |stage, input, data|
      if stage == "verify_shared_discovery"
        cites = entry_for(input.fetch("candidate"), @show.id, key).fetch("facts").last.fetch("source_ids")
        data.replace(localized_finance_issue(@show.id, key, cites))
      elsif stage == "shared_discovery" && input.key?("repair_findings")
        entry_for(data, @show.id, key).fetch("outcomes").clear
      end
    end

    owner = process(@show)
    assert_equal "coverage", owner.error_category
    assert_equal %w[shared_discovery verify_shared_discovery shared_discovery], stages
    assert_empty EndeavorHistoryEdition.all
  end

  test "the full recheck rejects a patch that assigns a mixed decision to the wrong work" do
    key = @minutes.items.find_by!(title: "Finance report").record_key
    @provider.alter = lambda do |stage, input, data|
      if stage == "shared_discovery"
        text = input.key?("repair_findings") ? "The newsletter received the Car Show allocation." : "The Car Show and Picnic were denied funding."
        entry_for(data, @show.id, key).fetch("facts").last["text"] = text
      elsif stage == "verify_shared_discovery"
        decision = entry_for(input.fetch("candidate"), @show.id, key).fetch("facts").last
        if decision.fetch("text").match?(/newsletter|denied/)
          data.replace(localized_finance_issue(@show.id, key, decision.fetch("source_ids")))
        end
      end
    end

    owner = process(@show)
    assert_equal "verification_failed", owner.error_category
    assert_equal %w[shared_discovery verify_shared_discovery shared_discovery verify_shared_discovery], stages
    assert_empty EndeavorHistoryEdition.all
  end

  test "a verified localization can resume a completed patch after interruption of its full recheck" do
    key = @minutes.items.find_by!(title: "Finance report").record_key
    verifier_calls = 0
    @provider.alter = lambda do |stage, input, data|
      next unless stage == "verify_shared_discovery"

      verifier_calls += 1
      if verifier_calls == 1
        cites = entry_for(input.fetch("candidate"), @show.id, key).fetch("facts").first.fetch("source_ids")
        data.replace(localized_finance_issue(@show.id, key, cites))
      elsif verifier_calls == 2
        raise EndeavorHistory::Error, "timeout"
      end
    end

    owner = process(@show)
    assert_equal "timeout", owner.error_category
    follower = process(@picnic)
    assert_equal "pending", follower.status
    assert_empty follower.steps
    travel 16.minutes do
      retry_run = EndeavorHistory::Processing.request(@show, retry_run: owner)
      EndeavorHistory::Processing.new(retry_run, provider: @provider).call
      assert_equal "succeeded", retry_run.reload.status
      assert_equal 2, stages.count("shared_discovery")
      assert_equal 3, verifier_calls
      EndeavorHistory::Processing.new(follower.reload, provider: @provider).call
      assert_equal "succeeded", follower.reload.status
      assert_equal 2, stages.count("shared_discovery")
    end
  end

  test "missing duplicate and foreign targets invalid citations and incomplete outcomes never publish" do
    input = shared_input
    candidate = @provider.call(stage: "shared_discovery", input: input, schema: EndeavorHistory::Schemas.shared_discovery).fetch("data")
    broken = [
      ->(data) { data["endeavors"].pop },
      ->(data) { data["endeavors"][1] = data["endeavors"][0].deep_dup },
      ->(data) { data["endeavors"][0]["endeavor_id"] = @withdrawn.id },
      ->(data) { data["endeavors"][0]["items"][0]["facts"][0]["source_ids"] = [ "invented" ] },
      ->(data) { data["endeavors"][0]["items"][0]["outcomes"] = [] }
    ]
    broken.each do |change|
      data = candidate.deep_dup
      change.call(data)
      assert_raises(EndeavorHistory::Error) { EndeavorHistory::Validate.shared_discovery!(data, input) }
    end
    @provider.alter = ->(stage, _input, data) { data["endeavors"].pop if stage == "shared_discovery" }
    assert_equal "coverage", process(@show).error_category
    assert_empty EndeavorHistoryEdition.all
  end

  test "one ambiguous target shares verification of clear targets and stays out of later paid discovery" do
    11.times { |index| @organization.endeavors.create!(title: "Active project #{index}", created_by: @manager) }
    ambiguous_revision = attest(minutes("Ambiguous meeting", 1.day.ago))
    original = ambiguous_revision.attributes
    @provider.alter = lambda do |stage, _input, data|
      mark_ambiguous(data, @picnic.id) if stage == "shared_discovery"
    end

    producer = process(@show)
    follower = process(@picnic)
    assert_equal "succeeded", producer.status
    assert_equal "ambiguous", follower.error_category
    assert_nil follower.edition
    assert_equal 0, follower.tokens
    @organization.endeavors.eligible_for_history.where.not(id: [ @show.id, @picnic.id ]).find_each do |endeavor|
      assert_equal "succeeded", process(endeavor).status
    end
    assert_equal %w[shared_discovery verify_shared_discovery summary verify_summary], stages
    extraction, verification = @provider.calls.first(2).map(&:last)
    assert_equal 14, extraction.fetch("endeavors").size
    assert_equal 13, verification.fetch("endeavors").size
    assert_equal extraction.fetch("source"), verification.fetch("source")
    assert_equal extraction.fetch("catalog"), verification.fetch("catalog")
    assert_not_includes verification.fetch("candidate").fetch("endeavors").pluck("endeavor_id"), @picnic.id
    result = EndeavorHistoryDiscovery.find_by!(owner_run: producer).result
    assert_equal verification.fetch("endeavors").pluck("id"), result.verification.fetch("verified_endeavor_ids")
    details = follower.discovery_ambiguity.metadata
    assert_equal ambiguous_revision.id, details.fetch("revision_id")
    assert_equal [ extraction.fetch("source").fetch("items").first.fetch("key") ], details.fetch("item_keys")
    assert_equal result.id, details.fetch("shared_result_id")

    @provider.alter = nil
    @provider.calls.clear
    later = attest(minutes("Later meeting", 1.hour.ago))
    updated = process(@picnic)
    assert_equal "succeeded", updated.status
    assert_equal [ later.id ], updated.edition.manifest.fetch("revisions").pluck("id")
    assert_equal [ later.id ], @provider.calls.filter_map { |_stage, input| input.dig("source", "revision_id") }.uniq
    assert_not_includes stages, "discovery"
    assert EndeavorHistory::Presenter.new(@picnic.reload).newer_minutes?
    assert_equal original, ambiguous_revision.reload.attributes

    manual = EndeavorHistory::Processing.request(@picnic, requester: @manager, force: true, meeting_id: ambiguous_revision.meeting_minutes.meeting_id)
    EndeavorHistory::Processing.new(manual, provider: @provider).call
    assert_equal "succeeded", manual.reload.status
    assert_includes manual.edition.manifest.fetch("revisions").pluck("id"), ambiguous_revision.id
  end

  test "an all ambiguous batch stops after one extraction" do
    @provider.alter = lambda do |stage, _input, data|
      data.fetch("endeavors").pluck("endeavor_id").each { |id| mark_ambiguous(data, id) } if stage == "shared_discovery"
    end

    assert_equal "ambiguous", process(@show).error_category
    assert_equal "shared_discovery_failed", process(@picnic).error_category
    assert_equal %w[shared_discovery], stages
    assert_nil EndeavorHistoryDiscovery.sole.result
    assert_empty EndeavorHistoryEdition.all
  end

  test "clear consumers can reuse the batch when the producer itself is ambiguous" do
    @provider.alter = ->(stage, _input, data) { mark_ambiguous(data, @show.id) if stage == "shared_discovery" }

    producer = process(@show)
    assert_equal "ambiguous", producer.error_category
    assert_nil producer.edition
    assert_equal producer, EndeavorHistoryDiscovery.sole.result.endeavor_history_run

    assert_equal "succeeded", process(@picnic).status
    assert_equal %w[shared_discovery verify_shared_discovery summary verify_summary], stages
  end

  test "interrupted extraction resumes at verification and consumers cannot start their own retries" do
    @provider.alter = ->(stage, _input, _data) { raise EndeavorHistory::Error, "timeout" if stage == "verify_shared_discovery" }
    owner = process(@show)
    assert_equal "timeout", owner.error_category
    follower = process(@picnic)
    assert_equal "pending", follower.status
    assert_equal %w[shared_discovery verify_shared_discovery], stages
    assert_empty follower.steps
    @provider.alter = nil
    travel 16.minutes do
      retry_run = EndeavorHistory::Processing.request(@show, retry_run: owner)
      EndeavorHistory::Processing.new(retry_run, provider: @provider).call
      assert_equal "succeeded", retry_run.reload.status
      assert_equal 1, stages.count("shared_discovery"), "A saved extraction must survive an interrupted verifier"
      assert owner.reload.steps.last["reserved"], "Unknown timeout costs remain reserved"
      EndeavorHistory::Processing.new(follower.reload, provider: @provider).call
      assert_equal "succeeded", follower.reload.status
      assert_equal 2, stages.count("verify_shared_discovery")
      assert_equal 1, EndeavorHistoryDiscovery.count
    end
  end

  test "daily budget failure cannot fan out or restart the next day" do
    ENV["ENDEAVOR_HISTORY_DAILY_TOKEN_BUDGET"] = "1"
    owner = process(@show)
    assert_equal "daily_budget", owner.error_category
    ENV["ENDEAVOR_HISTORY_DAILY_TOKEN_BUDGET"] = "500000"
    assert_equal "shared_discovery_failed", process(@picnic).error_category
    travel 1.day do
      assert_no_difference "EndeavorHistoryRun.count" do
        EndeavorHistoryReconcileJob.perform_now(@organization.id)
      end
      assert_equal "shared_discovery_failed", process(@unrelated).error_category
    end
    assert_empty @provider.calls
  end

  test "transport retries are bounded across all consumers and keep the saved extraction" do
    @provider.alter = ->(stage, _input, _data) { raise EndeavorHistory::Error, "provider_error" if stage == "verify_shared_discovery" }
    owner = process(@show)
    follower = process(@picnic)
    assert_equal "pending", follower.status
    2.times do |index|
      travel (index + 1) * 16.minutes do
        owner = EndeavorHistory::Processing.request(@show, retry_run: owner)
        EndeavorHistory::Processing.new(owner, provider: @provider).call
        assert_equal "provider_error", owner.reload.error_category
      end
    end
    assert_equal 1, stages.count("shared_discovery")
    assert_equal 3, stages.count("verify_shared_discovery")
    EndeavorHistory::Processing.new(follower.reload, provider: @provider).call
    assert_equal "shared_discovery_failed", follower.reload.error_category
    assert_equal "shared_discovery_failed", process(@unrelated).error_category
    travel 1.day do
      assert_no_difference "EndeavorHistoryRun.count" do
        EndeavorHistoryReconcileJob.perform_now(@organization.id)
      end
    end
    assert_equal 4, @provider.calls.size
  end

  test "accepted shared input and result provenance are protected by SQL and uniqueness" do
    process(@show)
    discovery = EndeavorHistoryDiscovery.first
    original = discovery.attributes
    statements = [
      "UPDATE endeavor_history_discoveries SET input = '{}'::jsonb WHERE id = #{discovery.id}",
      "UPDATE endeavor_history_discoveries SET result_id = NULL WHERE id = #{discovery.id}",
      "DELETE FROM endeavor_history_discoveries WHERE id = #{discovery.id}",
      "UPDATE endeavor_history_results SET candidate = '{}'::jsonb WHERE id = #{discovery.result_id}"
    ]
    statements.each do |sql|
      assert_raises(ActiveRecord::StatementInvalid) do
        ApplicationRecord.transaction(requires_new: true) { ApplicationRecord.connection.execute(sql) }
      end
      assert_equal original, discovery.reload.attributes
    end
    assert_raises(ActiveRecord::RecordNotUnique) do
      ApplicationRecord.transaction(requires_new: true) do
        EndeavorHistoryDiscovery.create!(organization: @organization, fingerprint: discovery.fingerprint, input: discovery.input)
      end
    end
    assert_equal "succeeded", process(@picnic).status
    assert_equal 1, stages.count("shared_discovery")
  end

  test "unaccepted coordination rows protect their input while allowing recovery progress" do
    @provider.alter = ->(stage, _input, _data) { raise EndeavorHistory::Error, "timeout" if stage == "shared_discovery" }
    process(@show)
    discovery = EndeavorHistoryDiscovery.first
    original = discovery.attributes
    assert_raises(ActiveRecord::StatementInvalid) do
      ApplicationRecord.transaction(requires_new: true) do
        discovery.update_columns(input: { "changed" => true })
      end
    end
    assert_equal original, discovery.reload.attributes
    discovery.update!(error_category: "worker_stalled")
    assert_equal "worker_stalled", discovery.reload.error_category
  end

  test "unmatched later minutes reuse prose without new summary calls" do
    previous = process(@show).edition
    later = minutes("Unmatched meeting", 1.day.ago)
    later.sections.first.items.destroy_all
    later.sections.first.items.create!(title: "Unrelated report", position: 1, behavior_type: "report_slot", body: "Membership renewals only.")
    attest(later)
    @provider.calls.clear
    current = process(@show).edition
    assert_equal %w[shared_discovery verify_shared_discovery], stages
    assert_equal previous.payload["overview"], current.payload["overview"]
    assert_equal previous.payload["meetings"], current.payload["meetings"]
  end

  test "concurrent consumer waits on the database lock and makes no provider calls" do
    follower = new_run(@picnic)
    waited = false
    @provider.alter = lambda do |stage, input, _data|
      next unless stage == "shared_discovery"
      consumer = EndeavorHistory::SharedDiscovery.new(follower, input)
      waited = Thread.new do
        begin
          consumer.fetch { flunk "Concurrent consumer must not become a paid producer" }
          false
        rescue EndeavorHistory::SharedDiscovery::Waiting
          true
        end
      end.value
    end
    assert_equal "succeeded", process(@show).status
    assert waited
    @provider.alter = nil
    EndeavorHistory::Processing.new(follower, provider: @provider).call
    assert_equal "succeeded", follower.reload.status
    assert_equal 1, stages.count("shared_discovery")
  end

  test "changed peer guidance and withdrawal stop shared work before a paid call" do
    run = new_run(@show)
    EndeavorHistory::Manage.change(@picnic, user: @manager, action: "guidance", lock_version: @picnic.lock_version, guidance: "Only last year's Picnic.")
    EndeavorHistory::Processing.new(run, provider: @provider).call
    assert_equal "superseded", run.reload.status
    assert_empty @provider.calls
    run = new_run(@unrelated)
    EndeavorHistory::Manage.change(@show, user: @manager, action: "withdraw", lock_version: @show.lock_version)
    EndeavorHistory::Processing.new(run, provider: @provider).call
    assert_equal "superseded", run.reload.status
    assert_empty @provider.calls
  end

  test "source changes during extraction prevent verification and publication" do
    @provider.alter = lambda do |stage, _input, _data|
      next unless stage == "shared_discovery"
      reopen(@minutes)
      @minutes.sections.first.items.first.update!(body: "Corrected source.")
      attest(@minutes)
    end
    assert_equal "superseded", process(@show).status
    assert_equal [ "shared_discovery" ], stages
    assert_empty EndeavorHistoryEdition.all
  end

  test "new attestation reuses old accounts and corrections replace only their source" do
    first = process(@show).edition
    process(@picnic)
    second_minutes = minutes("Later meeting", 1.day.ago)
    second_revision = attest(second_minutes)
    updated = process(@show).edition
    process(@picnic)
    assert_equal 2, stages.count("shared_discovery")
    assert_equal first.payload["meetings"].first, updated.payload["meetings"].find { |entry| entry["revision_id"] == @revision.id }
    reopen(@minutes)
    @minutes.sections.first.items.find_by!(title: "Finance report").update!(body: "The Car Show and Picnic each received $200.")
    replacement = attest(@minutes)
    assert_empty EndeavorHistory::Presenter.new(@show.reload).overview
    corrected = process(@show).edition
    process(@picnic)
    assert_equal 3, stages.count("shared_discovery")
    correction_input = @provider.calls.reverse.find { |stage, _| stage == "shared_discovery" }.last
    assert_equal 3, correction_input.fetch("source").fetch("items").size
    assert_equal [ replacement.id, second_revision.id ].sort, corrected.manifest["revisions"].pluck("id").sort
    assert_equal updated.payload["meetings"].find { |entry| entry["revision_id"] == second_revision.id },
      corrected.payload["meetings"].find { |entry| entry["revision_id"] == second_revision.id }
    assert_not_includes corrected.payload["evidence"].pluck("revision_id"), @revision.id
    assert_includes corrected.payload.to_json, "$200"
  end

  test "composition keeps older unresolved facts and cited outcomes and omits unrelated stored passages" do
    older = minutes("Synthetic ongoing business", 1.day.ago)
    report = older.items.find_by!(title: "Car Show update")
    report.update!(body: "<p>Two Car Show volunteer positions are still unfilled.</p><p>UNUSED_PARAGRAPH about unrelated administration.</p>")
    older_revision = attest(older)
    @provider.alter = lambda do |stage, _input, data|
      next unless stage == "shared_discovery"

      data.fetch("endeavors").each do |target|
        target.fetch("items").each { |entry| entry.fetch("facts").reject! { |fact| fact.fetch("text").include?("UNUSED_PARAGRAPH") } }
      end
    end
    first = process(@show).edition
    assert_includes first.payload.fetch("evidence").to_json, "UNUSED_PARAGRAPH"

    latest = attest(minutes("Synthetic subsequent meeting", 1.hour.ago))
    @provider.calls.clear
    edition = process(@show).edition
    assert_equal %w[shared_discovery verify_shared_discovery summary verify_summary], stages
    summary, verifier = @provider.calls.last(2).map(&:last)
    assert_equal [ latest.id ], summary.fetch("account_revision_ids")
    assert_equal summary.fetch("meetings"), verifier.fetch("meetings")
    old_evidence = summary.fetch("meetings").find { |source| source.fetch("revision_id") == older_revision.id }
    assert_includes old_evidence.to_json, "volunteer positions are still unfilled"
    assert_not_includes old_evidence.to_json, "UNUSED_PARAGRAPH"
    assert_not old_evidence.key?("coverage")
    assert_includes old_evidence.to_json, '"disposition":"adopted"'
    assert_includes edition.payload.fetch("evidence").to_json, "UNUSED_PARAGRAPH"
    assert_equal first.payload.fetch("meetings").find { |account| account.fetch("revision_id") == older_revision.id },
      edition.payload.fetch("meetings").find { |account| account.fetch("revision_id") == older_revision.id }

    raw = edition.payload.fetch("evidence")
    projected_bytes = [ summary, verifier ].map { |payload| JSON.generate(payload).bytesize }
    previous_bytes = [ summary, verifier ].map { |payload| JSON.generate(payload.merge("meetings" => raw)).bytesize }
    previous_bytes.zip(projected_bytes).each { |before, after| assert_operator after, :<, before }
    if ENV["HISTORY_PAYLOAD_REPORT"] == "1"
      puts({ stage: "composition", calls: 2, bytes_in: previous_bytes.zip(projected_bytes) }.to_json)
    end
  end

  test "a source-equivalent correction reuses all verified coverage and publishes rebound citations without calls" do
    prior = [ @show, @picnic, @unrelated ].map { |target| process(target).edition }
    previous_payloads = prior.map(&:payload)
    official = @revision.reload.attributes
    @provider.calls.clear

    reopen(@minutes)
    @minutes.update!(location_name: "Corrected room label")
    assert_empty @provider.calls
    replacement = attest(@minutes)
    refute_equal @revision.sha256, replacement.sha256
    revised = [ @show, @picnic, @unrelated ].map { |target| process(target).edition }

    assert_empty @provider.calls
    prior.zip(revised).each do |original, correction|
      assert_equal [ replacement.id ], correction.manifest.fetch("revisions").pluck("id")
      assert_equal original.payload.fetch("overview").pluck("text"), correction.payload.fetch("overview").pluck("text")
      assert_equal original.payload.fetch("evidence").sole.fetch("coverage").pluck("relevance"),
        correction.payload.fetch("evidence").sole.fetch("coverage").pluck("relevance")
      correction.source_links.each do |link|
        assert_equal replacement.id, link.minutes_revision_id
        history = EndeavorHistory::Presenter.new(correction.endeavor.reload)
        assert history.source(revision_id: replacement.id, record_key: link.record_key, unit_ids: link.source_ids)[:items].any?
      end
    end
    assert_equal previous_payloads, prior.map { |edition| edition.reload.payload }
    assert_equal official, @revision.reload.attributes

    assert_nil new_run(@show)
    EndeavorHistory::Processing.new(revised.first.endeavor_history_run, provider: @provider).call
    assert_empty @provider.calls
  end

  test "a one-item correction in 33 items checks all targets and composes only the affected history" do
    meeting_minutes = minutes("Synthetic 33-item meeting", 1.day.ago)
    30.times do |index|
      meeting_minutes.sections.first.items.create!(title: "Procedural item #{index + 1}", position: index + 4,
        behavior_type: "report_slot", body: "Routine administrative item #{index + 1}.")
    end
    original = attest(meeting_minutes)
    [ @show, @picnic, @unrelated ].each { |target| assert_equal "succeeded", process(target).status }
    @provider.calls.clear

    reopen(meeting_minutes)
    changed = meeting_minutes.sections.first.items.find_by!(title: "Car Show update")
    changed.update!(body: "The Car Show now needs three more volunteers.")
    replacement = attest(meeting_minutes)
    results = [ @picnic, @show, @unrelated ].map { |target| process(target) }

    assert_equal [ "succeeded" ] * 3, results.map(&:status)
    assert_equal %w[shared_discovery verify_shared_discovery summary verify_summary], stages
    discovery = @provider.calls.first.last
    assert_equal [ changed.record_key ], discovery.fetch("source").fetch("items").pluck("key")
    assert_equal [ @show.id, @picnic.id, @unrelated.id ], discovery.fetch("endeavors").pluck("id")
    assert_equal @show.id, @provider.calls.third.last.fetch("endeavor").fetch("id")
    results.each do |run|
      evidence = run.edition.payload.fetch("evidence").find { |meeting| meeting.fetch("revision_id") == replacement.id }
      assert_equal 33, evidence.fetch("coverage").size
      assert_not_includes run.edition.payload.fetch("evidence").pluck("revision_id"), original.id
    end
    assert_includes results.second.edition.payload.to_json, "three more volunteers"
  end

  test "a changed section heading runs the bounded full-source correction check" do
    [ @show, @picnic, @unrelated ].each { |target| process(target) }
    @provider.calls.clear
    reopen(@minutes)
    @minutes.sections.first.update!(title: "Committee and finance context")
    attest(@minutes)

    run = process(@show)
    assert_equal "succeeded", run.status
    assert_equal "shared_discovery", stages.first
    assert_equal 3, @provider.calls.first.last.fetch("source").fetch("items").size
  end

  test "an explicit dependency on an earlier item rechecks the full meeting" do
    [ @show, @picnic, @unrelated ].each { |target| process(target) }
    @provider.calls.clear
    reopen(@minutes)
    @minutes.items.find_by!(title: "Car Show update").update!(body: "Use the amount from the earlier report for the Car Show.")
    attest(@minutes)

    assert_equal "succeeded", process(@show).status
    assert_equal "shared_discovery", stages.first
    assert_equal 3, @provider.calls.first.last.fetch("source").fetch("items").size
  end

  test "a motion moved out of a deleted mixed-finance item stays in both histories with its new source" do
    use_source_mentions_for_discovery
    [ @show, @picnic, @unrelated ].each { |target| assert_equal "succeeded", process(target).status }
    @provider.calls.clear
    reopen(@minutes)
    original = @minutes.items.find_by!(title: "Finance report")
    destination = @minutes.items.find_by!(title: "Unrelated report")
    original.outcomes.sole.update!(minutes_item: destination)
    original_key = original.record_key
    original.destroy!
    replacement = attest(@minutes)

    runs = [ @show, @picnic, @unrelated ].map { |target| process(target) }
    assert_equal [ "succeeded" ] * 3, runs.map(&:status)
    assert_equal [ destination.record_key ], @provider.calls.first.last.dig("source", "items").pluck("key")
    assert_equal 1, stages.count("shared_discovery")
    assert_equal [ @show.id, @picnic.id ], @provider.calls.filter_map { |stage, input| input.dig("endeavor", "id") if stage == "summary" }
    runs.first(2).each do |run|
      links = run.edition.source_links
      assert_not_includes links.pluck(:record_key), original_key
      moved = links.find_by!(record_key: destination.record_key)
      assert_equal [ "r#{replacement.id}:#{destination.record_key}:outcome:0" ], moved.source_ids
      refute_includes run.edition.payload.to_json, "each received"
    end
  end

  test "a deleted motion leaves both histories and a new motion appears only in the affected history" do
    use_source_mentions_for_discovery
    [ @show, @picnic, @unrelated ].each { |target| assert_equal "succeeded", process(target).status }
    @provider.calls.clear
    reopen(@minutes)
    finance = @minutes.items.find_by!(title: "Finance report")
    finance.outcomes.sole.destroy!
    finance.outcomes.create!(kind: "motion", position: 1, text: "Spend $50 for Car Show signs.", disposition: "postponed")
    replacement = attest(@minutes)

    show, picnic = [ @show, @picnic ].map { |target| process(target).edition }
    assert_equal [ finance.record_key ], @provider.calls.first.last.dig("source", "items").pluck("key")
    assert_equal 1, stages.count("shared_discovery")
    assert_includes show.payload.to_json, "Spend $50 for Car Show signs."
    assert_includes show.payload.to_json, '"disposition":"postponed"'
    assert_not_includes picnic.payload.slice("overview", "meetings").to_json, "Spend $50 for Car Show signs."
    outcome_source = "r#{replacement.id}:#{finance.record_key}:outcome:0"
    assert_includes show.source_links.flat_map(&:source_ids), outcome_source
    assert_not_includes picnic.source_links.flat_map(&:source_ids), outcome_source
    [ show, picnic ].each do |edition|
      assert_equal [ replacement.id ], edition.manifest.fetch("revisions").pluck("id")
      assert_not_includes edition.payload.to_json, "Allocate $100 to the Car Show and Picnic."
    end
  end

  test "a changed primary link and a new untagged report can change both old and new histories" do
    use_source_mentions_for_discovery
    [ @show, @picnic, @unrelated ].each { |target| assert_equal "succeeded", process(target).status }
    baseline = minutes("Association correction meeting", 1.day.ago)
    linked = baseline.sections.first.items.create!(title: "Staffing", position: 4, behavior_type: "report_slot",
      endeavor: @show, body: "Three volunteers are needed at the sign-in table.")
    attest(baseline)
    [ @show, @picnic, @unrelated ].each { |target| assert_equal "succeeded", process(target).status }
    @provider.calls.clear

    reopen(baseline)
    linked.update!(endeavor: @picnic)
    added = baseline.sections.first.items.create!(title: "Incidental comment", position: 5, behavior_type: "report_slot",
      body: "Members agreed to lend the Car Show two tents.")
    replacement = attest(baseline)
    show, picnic, unrelated = [ @show, @picnic, @unrelated ].map { |target| process(target) }

    assert_equal [ "succeeded" ] * 3, [ show, picnic, unrelated ].map(&:status)
    assert_equal [ linked.record_key, added.record_key ], @provider.calls.first.last.dig("source", "items").pluck("key")
    assert_equal 1, stages.count("shared_discovery")
    assert show.edition.source_links.exists?(minutes_revision_id: replacement.id, record_key: added.record_key)
    assert_not show.edition.source_links.exists?(record_key: linked.record_key)
    assert picnic.edition.source_links.exists?(minutes_revision_id: replacement.id, record_key: linked.record_key)
    assert_not picnic.edition.source_links.exists?(record_key: added.record_key)
    assert_empty unrelated.edition.source_links
  end

  test "a newer attestation interrupts a correction before publication" do
    [ @show, @picnic, @unrelated ].each { |target| process(target) }
    @provider.calls.clear
    reopen(@minutes)
    changed = @minutes.items.find_by!(title: "Car Show update")
    changed.update!(body: "The Car Show needs two volunteers.")
    attest(@minutes)
    @provider.alter = lambda do |stage, _input, _data|
      next unless stage == "verify_shared_discovery"

      reopen(@minutes)
      changed.update!(body: "All Car Show volunteer positions are filled.")
      attest(@minutes)
    end

    run = process(@show)
    assert_equal [ "superseded", "source_changed" ], [ run.status, run.error_category ]
    assert_nil run.edition
    assert_equal %w[shared_discovery verify_shared_discovery], stages
    assert_equal 1, @show.history_editions.count
  end

  test "turning off shared work stops queued groups without paid target fallback" do
    run = new_run(@show)
    ENV["ENDEAVOR_HISTORY_SHARED_DISCOVERY_ENABLED"] = "0"
    EndeavorHistory::Processing.new(run, provider: @provider).call
    assert_equal "disabled", run.reload.error_category
    assert_empty @provider.calls
  end

  test "completion stops queued work and preserves the existing history" do
    previous = process(@show).edition
    attest(minutes("Later meeting", 1.day.ago))
    pending = new_run(@show)
    @provider.calls.clear

    @show.complete!(@manager)
    EndeavorHistory::Processing.new(pending, provider: @provider).call
    assert_equal [ "superseded", "completed", 0 ], [ pending.reload.status, pending.error_category, pending.tokens ]
    assert_equal previous, EndeavorHistory::Presenter.new(@show).edition
    error = assert_raises(EndeavorHistory::Error) do
      EndeavorHistory::Processing.request(@show, requester: @manager, force: true)
    end
    assert_equal "completed", error.category
    assert_empty @provider.calls

    @show.reopen!
    newer = attest(minutes("Meeting after reopening", 1.hour.ago))
    reopened = process(@show)
    assert_equal "succeeded", reopened.status
    assert_includes reopened.edition.manifest.fetch("revisions").pluck("id"), newer.id
  end

  test "completion during an extraction prevents further calls and publication" do
    @provider.alter = ->(stage, _input, _data) { @show.complete!(@manager) if stage == "shared_discovery" }

    run = process(@show)
    assert_equal [ "superseded", "completed" ], [ run.status, run.error_category ]
    assert run.steps.sole.fetch("reserved")
    assert_equal %w[shared_discovery], stages
    assert_nil run.edition
  end

  test "manual searches retain target scope and revoked authority blocks them" do
    run = EndeavorHistory::Processing.request(@show, requester: @manager, force: true, meeting_id: @minutes.meeting_id)
    EndeavorHistory::Processing.new(run, provider: @provider).call
    assert_equal "succeeded", run.reload.status
    assert_equal %w[discovery verify_discovery summary verify_summary], stages
    assert_empty EndeavorHistoryDiscovery.all
    denied = EndeavorHistory::Processing.request(@picnic, requester: @manager, force: true)
    @manager.permission_grants.find_by!(capability: "manage_agendas").destroy!
    before = @provider.calls.size
    EndeavorHistory::Processing.new(denied, provider: @provider).call
    assert_equal "forbidden", denied.reload.error_category
    assert_equal before, @provider.calls.size
  end

  private

  def stages = @provider.calls.map(&:first)

  def mark_ambiguous(data, endeavor_id)
    item = data.fetch("endeavors").find { |entry| entry.fetch("endeavor_id") == endeavor_id }.fetch("items").first
    item.merge!("relevance" => "ambiguous", "reason" => "The source could refer to two annual events.", "facts" => [])
  end

  def entry_for(candidate, target_id, key)
    target = candidate.fetch("endeavors").find { |entry| entry.fetch("endeavor_id") == target_id }
    target.fetch("items").find { |entry| entry.fetch("key") == key }
  end

  def localized_finance_issue(target_id, key, cites)
    { "valid" => false, "issues" => [ { "message" => "Wrong allocation amount.", "source_ids" => cites,
      "locations" => [ { "endeavor_id" => target_id, "item_key" => key } ] } ] }
  end

  def use_source_mentions_for_discovery
    @provider.alter = lambda do |stage, input, data|
      next unless stage == "shared_discovery"

      items = input.fetch("source").fetch("items").index_by { |item| item.fetch("key") }
      input.fetch("endeavors").zip(data.fetch("endeavors")).each do |target, result|
        result.fetch("items").each do |entry|
          item = items.fetch(entry.fetch("key"))
          units = item.fetch("units").reject { |unit| unit["kind"] == "title" }
          matches = units.select { |unit| item["primary_endeavor_id"] == target["id"] || unit["text"].include?(target.fetch("title")) }
          entry["relevance"] = matches.empty? ? "no_match" : "related"
          entry["facts"] = matches.map { |unit| { "text" => unit.fetch("text"), "kind" => "report", "source_ids" => [ unit.fetch("id") ] } }
          entry.fetch("outcomes").each { |outcome| outcome["relevant"] = matches.pluck("id").include?(outcome.fetch("source_id")) }
        end
      end
    end
  end

  def new_run(endeavor)
    EndeavorHistory::Processing.request(endeavor, attestation_request: EndeavorHistory::Requests.latest(endeavor))
  end

  def process(endeavor)
    run = new_run(endeavor)
    EndeavorHistory::Processing.new(run, provider: @provider).call
    run.reload
  end

  def shared_input
    group = EndeavorHistory::Requests.latest(@show).metadata.fetch("shared_discovery")
    { "endeavors" => group.fetch("targets"), "source" => EndeavorHistory::SourceDocument.new(@revision).payload }
  end

  def minutes(title, starts_at)
    meeting = create_meeting!(organization: @organization, meeting_body: @body, starts_at: starts_at, title: title)
    minutes = MeetingMinutes.create_from_meeting!(meeting: meeting)
    section = minutes.sections.first
    item = section.items.create!(title: "Finance report", position: 1, behavior_type: "report_slot", body: "The Car Show and Picnic each received $100.")
    item.outcomes.create!(kind: "motion", position: 1, text: "Allocate $100 to the Car Show and Picnic.", disposition: "adopted")
    section.items.create!(title: "Car Show update", position: 2, behavior_type: "report_slot", endeavor: @show, body: "The Car Show still needs volunteers.")
    section.items.create!(title: "Unrelated report", position: 3, behavior_type: "report_slot", body: "UNRELATED_CANARY membership renewal.")
    minutes
  end

  def attest(minutes)
    confirmation = OfficialActionConfirmation.record_external!(minutes: minutes, user: @manager, action: "attest", evidence_note: "Synthetic shared discovery test.")
    minutes.attest_with_confirmation!(confirmation: confirmation)
    minutes.reload.current_revision
  end

  def reopen(minutes)
    confirmation = OfficialActionConfirmation.record_external!(minutes: minutes, user: @manager, action: "reopen", evidence_note: "Synthetic correction.", action_payload: { "reason" => "Correct the financial report." })
    minutes.reopen_with_confirmation!(confirmation: confirmation)
  end
end
