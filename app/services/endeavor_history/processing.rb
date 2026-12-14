module EndeavorHistory
  class Processing
    def self.request(endeavor, requester: nil, force: false, meeting_id: nil, attestation_request: nil, retry_run: nil, backfill: false)
      raise Error, "disabled" unless Config.enabled?
      raise Error, "forbidden" if requester && !requester.can?("manage_agendas")
      if meeting_id && !Sources.new(endeavor).revisions.any? { |revision| revision.meeting_minutes.meeting_id == meeting_id }
        raise Error, "no_sources"
      end
      run = endeavor.with_lock do
        raise Error, "completed" if endeavor.completed?
        raise Error, "withdrawn" if endeavor.history_withdrawn?
        manifest = Sources.new(endeavor).manifest
        if attestation_request
          next unless Requests.valid?(endeavor, attestation_request, manifest)
          next unless Requests.pending(endeavor)&.id == attestation_request.id
        end
        recovery = nil
        if retry_run
          retry_run.reload
          next unless retry_run.endeavor_id == endeavor.id && Requests.retryable?(retry_run)
          latest_attempt = Requests.latest_attempt(retry_run)
          next latest_attempt unless latest_attempt.id == retry_run.id
          if Sources.dependencies(retry_run.manifest) != Sources.dependencies(manifest)
            Requests.defer_recovery(retry_run)
            next retry_run
          end
          recovery = Requests.metadata(retry_run)
          requester = retry_run.requested_by
          meeting_id = recovery["meeting_id"]
          force = true
        end
        existing = endeavor.history_runs.active.first
        if existing
          if Requests.authorized_run?(existing)
            next existing
          else
            existing.update!(status: "failed", error_category: "unproven_request", finished_at: Time.current)
          end
        end
        raise Error, "no_sources" if manifest["revisions"].empty?
        fingerprint = Sources.digest(manifest)
        latest = endeavor.history_runs.order(id: :desc).detect do |candidate|
          Sources.dependencies(candidate.manifest) == Sources.dependencies(manifest) &&
            (candidate.status == "succeeded" || Requests.authorized_run?(candidate))
        end
        if latest && !force && (latest.status == "succeeded" || latest.manifest["configuration"] == manifest["configuration"])
          if attestation_request && latest.terminal?
            endeavor.history_events.create!(action: "attestation_resolved", endeavor_history_run: latest,
              metadata: { "attestation_request_id" => attestation_request.id, "status" => latest.status })
          end
          next latest
        end
        next unless requester || attestation_request || retry_run || backfill
        token_id = if retry_run
          retry_run.agent_access_token_id
        elsif requester
          Current.agent_access_token&.id
        end
        run = endeavor.history_runs.create!(manifest: manifest, fingerprint: fingerprint, requested_by: requester,
          agent_access_token_id: token_id)
        trigger = if requester
          "manual"
        elsif backfill
          "backfill"
        else
          "attestation"
        end
        metadata = recovery&.deep_dup || { "meeting_id" => meeting_id, "force" => force, "refresh" => force && requester.present?, "trigger" => trigger }
        metadata["retry_root_id"] = retry_run ? Requests.retry_root(retry_run) : run.id
        metadata["retry_of_id"] = retry_run.id if retry_run
        metadata["attestation_request_id"] = attestation_request.id if attestation_request
        if attestation_request && !recovery
          metadata["trigger_revision_id"] = attestation_request.metadata["revision_id"]
          metadata["revision_ids"] = Requests.revision_ids(endeavor, manifest)
          metadata["shared_discovery"] = attestation_request.metadata["shared_discovery"]
          metadata["shared_revision_id"] = attestation_request.metadata["revision_id"] if metadata["shared_discovery"]
        end
        metadata["refresh_id"] ||= run.id if metadata["refresh"]
        endeavor.history_events.create!(action: "requested", actor: requester, endeavor_history_run: run,
          agent_access_token_id: run.agent_access_token_id, metadata: metadata)
        run
      end
      if run&.status == "pending"
        begin
          job = EndeavorHistoryJob.perform_later(run.id)
        rescue StandardError => error
          Rails.logger.warn("Endeavor history run #{run.id} enqueue failed (#{error.class.name})")
        end
        unless job && job.successfully_enqueued?
          run.with_lock do
            run.update!(status: "failed", error_category: "queue_error", finished_at: Time.current) if run.status == "pending"
          end
        end
      end
      run
    end

    def initialize(run, provider: Provider.new)
      @run = run
      @endeavor = run.endeavor
      @provider = provider
      @reuse = Reuse.new(run)
      @correction_sources = {}
    end

    def call
      claimed = @run.with_lock do
        next false unless @run.status == "pending"
        @run.update!(status: "running", started_at: Time.current, heartbeat_at: Time.current)
        true
      end
      return unless claimed
      @request = Requests.metadata(@run)
      @shared_group = @request["shared_discovery"]
      ensure_current!
      documents = Sources.new(@endeavor).documents
      @guidance = @endeavor.history_guidances.find_by(id: @run.manifest["guidance_id"])&.body.to_s
      automatic = @request["attestation_request_id"].present?
      selected_ids = if automatic
        requested = @request["revision_ids"] || Requests.revision_ids(@endeavor, @run.manifest)
        blocked = Requests.blocked_shared_revision_ids(@endeavor) - [ @request["shared_revision_id"] ]
        requested - blocked
      elsif @request["meeting_id"]
        documents.select { |document| document["meeting_id"] == @request["meeting_id"] }.pluck("revision_id")
      end
      meetings = documents.filter_map do |document|
        if selected_ids && !refresh?(document) && (retained = retained_meeting(document))
          record_reuse("discovery", "edition_id" => previous_edition.id, "revision_id" => document["revision_id"], "retained" => true)
          retained
        elsif !selected_ids || selected_ids.include?(document["revision_id"])
          discover(document)
        end
      end
      summary = compose(meetings)
      publish!(summary, meetings)
    rescue SharedDiscovery::Waiting
      @run.with_lock do
        @run.update!(status: "pending", heartbeat_at: Time.current) unless @run.terminal?
      end
      EndeavorHistoryJob.set(wait: 1.minute).perform_later(@run.id) unless @run.terminal?
    rescue Error => error
      finish_failure(error.category, details: error.details)
    rescue StandardError => error
      finish_failure("worker_error")
      Rails.logger.error("Endeavor history run #{@run.id} failed (#{error.class.name})")
      raise
    end

    private

    def previous_edition
      return @previous_edition if defined?(@previous_edition)
      @previous_edition = @endeavor.history_editions.order(id: :desc).detect do |edition|
        Sources.identity(edition.manifest) == Sources.identity(@run.manifest)
      end
    end

    def retained_meeting(document)
      return unless previous_edition
      previous_edition.payload.fetch("evidence").find do |meeting|
        meeting["revision_id"] == document["revision_id"] && meeting["sha256"] == document["sha256"]
      end
    end

    def discover(document)
      unless refresh?(document)
        legacy = @reuse.legacy_meeting(document)
        if legacy
          edition, meeting = legacy
          record_reuse("discovery", "edition_id" => edition.id, "revision_id" => document["revision_id"])
          return meeting
        end
      end
      shared = @shared_group && document["revision_id"] == @request["shared_revision_id"]
      correction = if @request["attestation_request_id"] && !refresh?(document)
        CorrectionCoverage.for(run: @run, document: document, shared_targets: shared ? @shared_group.fetch("targets") : nil)
      end
      items = correction ? correction.source.changed_items : document.fetch("items")
      results = correction ? correction.retained(@endeavor.id) : []
      # Negative coverage also costs output tokens for every target/item pair.
      # Leave roughly 200 tokens per entry under the configured output ceiling.
      coverage_limit = Config.max_output_tokens / 200
      target_count = shared ? @shared_group.fetch("targets").size : 1
      raise Error, "input_limit" if shared && (target_count.zero? || target_count > coverage_limit)
      item_limit = shared ? coverage_limit / target_count : nil
      # Keep source items whole. Oversized single items stop explicitly rather than losing text.
      batches = []
      items.each do |item|
        candidate = (batches.last || []) + [ item ]
        if batches.empty? || JSON.generate(candidate).bytesize > Config.max_input_bytes / 3 || (item_limit && candidate.size > item_limit)
          batches << [ item ]
        else
          batches[-1] = candidate
        end
      end
      batches.each do |batch|
        source = document.merge("items" => batch, "target_endeavor_id" => @endeavor.id)
        output = if shared
          shared_discover(source)
        else
          input = { "endeavor" => @run.manifest["endeavor"], "catalog" => @run.manifest["catalog"], "guidance" => @guidance, "source" => source }
          input["identity_version"] = @run.manifest.slice("guidance_id", "generation")
          input["refresh_id"] = refresh_id if refresh?(document)
          generate_verified("discovery", input, Schemas.discovery) { |data| Validate.discovery!(data, source) }
        end
        results.concat(output.fetch("items"))
      end
      if correction
        by_key = results.index_by { |entry| entry.fetch("key") }
        results = document.fetch("items").map { |item| by_key.fetch(item.fetch("key")) }
        Validate.discovery!({ "items" => results }, document.merge("target_endeavor_id" => @endeavor.id))
        @correction_sources[document.fetch("revision_id")] = correction.source
        record_reuse("discovery", "edition_id" => correction.edition_id(@endeavor.id),
          "revision_id" => document.fetch("revision_id"), "prior_revision_id" => correction.source.previous.fetch("revision_id"),
          "retained_item_count" => results.length - items.length)
      end
      facts = results.flat_map do |entry|
        entry.fetch("facts").each_with_index.map do |fact, index|
          fact.merge("id" => "e#{@endeavor.id}:r#{document['revision_id']}:#{entry['key']}:fact:#{index}")
        end
      end
      source_ids = facts.flat_map { |fact| fact["source_ids"] }.uniq
      # Preserve the whole associated item as context, but only selected units are featured.
      selected = document["items"].select { |item| item["units"].any? { |unit| source_ids.include?(unit["id"]) } }
      document.merge("items" => selected, "facts" => facts, "coverage" => results, "normalization_version" => SourceDocument::VERSION)
    end

    def shared_discover(source)
      input = { "attestation_group_id" => @shared_group.fetch("id"), "endeavors" => @shared_group.fetch("targets"),
        "catalog" => @run.manifest.fetch("catalog"), "source" => source.except("target_endeavor_id") }
      result = SharedDiscovery.new(@run, input).fetch do
        generate_verified("shared_discovery", input, Schemas.shared_discovery) { |data| Validate.shared_discovery!(data, input) }
        @reuse.verified("shared_discovery", input)
      end
      ensure_current!
      Validate.shared_discovery!(result.candidate, input)
      Validate.verification!(result.verification, source_ids(input))
      unless result.endeavor_history_run_id == @run.id
        record_reuse("discovery", "shared_result_id" => result.id, "producer_run_id" => result.endeavor_history_run_id,
          "revision_id" => source.fetch("revision_id"))
      end
      entry = result.candidate.fetch("endeavors").find { |target| target["endeavor_id"] == @endeavor.id }
      hold_ambiguous_target!(entry, source, shared_result_id: result.id)
      raise Error, "verification_failed" unless result.verification.fetch("verified_endeavor_ids", []).include?(@endeavor.id)
      entry
    end

    def hold_ambiguous_target!(entry, source, shared_result_id: nil)
      keys = Validate.ambiguous_item_keys(entry)
      return if keys.empty?

      raise Error.new("ambiguous", details: { "revision_id" => source.fetch("revision_id"), "item_keys" => keys,
        "shared_result_id" => shared_result_id }.compact)
    end

    def verification_payload(stage, input, candidate)
      return input.merge("candidate" => candidate) unless stage == "shared_discovery"

      entries = candidate.fetch("endeavors")
      clear = entries.select { |entry| Validate.ambiguous_item_keys(entry).empty? }
      if clear.empty?
        target = entries.find { |entry| entry["endeavor_id"] == @endeavor.id }
        hold_ambiguous_target!(target, input.fetch("source"))
      end
      ids = clear.pluck("endeavor_id")
      input.merge("endeavors" => input.fetch("endeavors").select { |target| ids.include?(target.fetch("id")) },
        "candidate" => { "endeavors" => clear })
    end

    def compose(meetings)
      previous = previous_edition
      prior_payload = previous&.payload
      if prior_payload && @correction_sources.present?
        prior_payload = CorrectionSummary.rebind(prior_payload, meetings, @correction_sources)
      end
      evidence = prior_payload ? prior_payload.fetch("evidence").index_by { |meeting| meeting["revision_id"] } : {}
      retained = prior_payload ? prior_payload.fetch("meetings").select do |account|
        meeting = meetings.find { |entry| entry["revision_id"] == account["revision_id"] }
        old = evidence[account["revision_id"]]
        meeting && old && meeting["sha256"] == old["sha256"] && meeting["facts"] == old["facts"] && !refresh?(meeting)
      end : []
      relevant = ->(entries) { entries.select { |meeting| meeting["facts"].any? }.map { |meeting| meeting.slice("revision_id", "sha256", "facts") } }
      unchanged = prior_payload && relevant.call(meetings) == relevant.call(prior_payload.fetch("evidence"))
      if unchanged && !@request["refresh"]
        record_reuse("summary", "edition_id" => previous.id)
        return prior_payload.slice("overview", "meetings")
      end
      return { "overview" => [], "meetings" => [] } unless meetings.any? { |meeting| meeting["facts"].any? }
      ids = meetings.select { |meeting| meeting["facts"].any? }.pluck("revision_id") - retained.pluck("revision_id")
      context = { "endeavor" => @run.manifest["endeavor"], "guidance" => @guidance,
        "meetings" => SummarySource.project(meetings), "account_revision_ids" => ids }
      context["identity_version"] = @run.manifest.slice("guidance_id", "generation")
      context["refresh_id"] = refresh_id if @request["refresh"]
      summary = generate_verified("summary", context, Schemas.summary) { |data| Validate.summary!(data, meetings, account_revision_ids: ids) }
      accounts = (retained + summary.fetch("meetings")).index_by { |account| account["revision_id"] }
      summary.merge("meetings" => meetings.filter_map { |meeting| accounts[meeting["revision_id"]] })
    end

    def refresh?(document)
      @request["refresh"] && (!@request["meeting_id"] || document["meeting_id"] == @request["meeting_id"])
    end

    def refresh_id = @request["refresh_id"] || @run.id

    def record_reuse(stage, metadata)
      @endeavor.history_events.create!(action: "reused", endeavor_history_run: @run, metadata: metadata.merge("stage" => stage))
    end

    def generate_verified(stage, input, schema, reuse: true)
      if reuse && (result = @reuse.verified(stage, input))
        yield result.candidate
        Validate.verification!(result.verification, source_ids(input))
        record_reuse(stage, "result_id" => result.id)
        return result.candidate
      end
      repair = nil
      if reuse && stage == "discovery" && (previous = @reuse.comparison_candidate(input))
        yield previous.candidate
        report = invoke("verify_discovery", input.merge("candidate" => previous.candidate), Schemas.verification)
        begin
          Validate.verification!(report, source_ids(input))
          ensure_current!
          @reuse.save(stage, input, previous.candidate, report)
          record_reuse(stage, "result_id" => previous.id, "comparison_rechecked" => true)
          return previous.candidate
        rescue Error => error
          repair = { "category" => error.category, "candidate" => previous.candidate, "verification" => report, "structural_findings" => error.details }
        end
      end
      2.times do |attempt|
        localized = SharedRepair.plan(input, repair) if stage == "shared_discovery" && repair
        request_input = if localized
          localized.request
        elsif repair
          input.merge("repair_findings" => repair)
        else
          input
        end
        candidate = invoke(stage, request_input, schema, reuse: reuse)
        begin
          candidate = localized.merge(candidate, request_input) if localized
          yield candidate
          verification_input = verification_payload(stage, input, candidate)
          if repair
            verification_input = verification_input.merge("recheck_after_repair" => localized ? "localized" : "whole_batch")
          end
          report = invoke("verify_#{stage}", verification_input, Schemas.verification, reuse: reuse)
          allowed = source_ids(input)
          Validate.verification!(report, allowed)
          ensure_current!
          report = report.merge("verified_endeavor_ids" => verification_input.fetch("endeavors").pluck("id")) if stage == "shared_discovery"
          @reuse.save(stage, input, candidate, report)
          return candidate
        rescue Error => error
          # Transport, budget, and stale-authority failures are not content repairs.
          raise if stage == "shared_discovery" && error.category == "ambiguous"
          raise if attempt == 1 || !%w[coverage ambiguous invalid_output invalid_citation verification_failed].include?(error.category)
          repair = { "category" => error.category, "candidate" => candidate, "verification" => report, "structural_findings" => error.details }
        end
      end
    end

    def source_ids(input)
      documents = input["source"] ? [ input["source"] ] : input.fetch("meetings")
      documents.flat_map { |document| document.fetch("items").flat_map { |item| item.fetch("units").map { |unit| unit["id"] } } }
    end

    def invoke(stage, input, schema, reuse: false)
      ensure_current!
      serialized = JSON.generate(Provider.wire_input(stage, input))
      raise Error, "input_limit" if serialized.bytesize > Config.max_input_bytes
      if reuse && (completed = @reuse.completed_call(stage, input))
        prior_run, step = completed
        record_reuse(stage, "run_id" => prior_run.id, "input_sha256" => step["input_sha256"])
        return step.fetch("data")
      end
      index = attempt = nil
      @endeavor.organization.with_lock do
        @run.reload
        raise Error, "superseded" unless @run.status == "running"
        raise Error, "call_budget" if @run.steps.length >= Config.max_calls
        # Reserve conservatively before making a paid call, including responses lost to timeouts.
        signature = Config.stage_signature(stage)
        instructions = Prompt.instructions(stage, model: signature.fetch("model"))
        reserved = serialized.bytesize + instructions.bytesize + JSON.generate(Schemas.provider_schema(stage, schema)).bytesize + Config.max_output_tokens
        used = EndeavorHistoryRun.joins(:endeavor).where(endeavors: { organization_id: @endeavor.organization_id })
          .where(updated_at: Time.current.beginning_of_day..).sum do |run|
            run.steps.sum { |step| step["at"] && Time.iso8601(step["at"]) >= Time.current.beginning_of_day ? step.fetch("total_tokens", 0).to_i : 0 }
          end
        raise Error, "daily_budget" if used + reserved > Config.daily_token_budget
        index = @run.steps.length
        configuration = signature.slice("model", "reasoning")
        unless configuration["model"] == @run.manifest.dig("configuration", "models", stage) &&
            configuration["reasoning"] == @run.manifest.dig("configuration", "reasoning", stage)
          raise Error, "source_changed"
        end
        attempt = AiAttempt.reserve!(organization: @endeavor.organization, actor_id: @run.requested_by_id, workflow: "history",
          meeting_id: trigger_meeting_id, project: @request["trigger"].in?(%w[manual backfill]),
          task_id: @request["retry_root_id"] || @run.id,
          stage:, source_id: @run.id, sequence: index, purpose: purpose(input), model: configuration["model"], reasoning: configuration["reasoning"],
          input_bound: reserved - Config.max_output_tokens, output_bound: Config.max_output_tokens)
        next if attempt.status == "declined"

        @provider.configuration = configuration if @provider.respond_to?(:configuration=)
        step = { "stage" => stage, "input_sha256" => Sources.digest(input),
          "total_tokens" => reserved, "reserved" => true, "at" => Time.current.iso8601, "reasoning" => configuration["reasoning"],
          "configuration_sha256" => Sources.digest(signature), "model" => configuration["model"] }
        repair_scope = input["repair_findings"]&.fetch("scope", "whole_batch") if stage == "shared_discovery"
        repair_scope = input["recheck_after_repair"] if stage == "verify_shared_discovery"
        if repair_scope
          step["repair"] = { "scope" => repair_scope,
            "items" => input.fetch("source").fetch("items").size, "targets" => input.fetch("endeavors").size }
        end
        @run.update!(steps: @run.steps + [ step ], heartbeat_at: Time.current)
      end
      attempt.check!
      result = @provider.call(stage: stage, input: input, schema: schema) do |metadata|
        attempt.record!(metadata, status: "pending")
      end
      attempt.record!(result, status: "succeeded")
      @run.with_lock do
        # Completing the Endeavor can stop the run while a provider call is in flight.
        raise Error, "superseded" if @run.terminal?
        steps = @run.steps.deep_dup
        usage = result.fetch("total_tokens", 0).to_i
        recorded = result.merge("reserved" => usage <= 0)
        recorded["total_tokens"] = steps[index]["total_tokens"] if usage <= 0
        steps[index].merge!(recorded)
        @run.update!(steps: steps, heartbeat_at: Time.current)
      end
      result.fetch("data")
    rescue AiAttempt::Declined => error
      raise Error, error.message
    rescue Error => error
      attempt&.record!({}, status: "failed", reason: error.category)
      raise
    end

    def trigger_meeting_id
      return unless @request["trigger"] == "attestation"

      @trigger_meeting_id ||= begin
        revision = @request["trigger_revision_id"] || @request["shared_revision_id"] ||
          @endeavor.history_events.find_by(id: @request["attestation_request_id"], action: "attestation_requested")&.metadata&.fetch("revision_id", nil)
        MinutesRevision.joins(:meeting_minutes).where(id: revision, meeting_minutes: { organization_id: @endeavor.organization_id })
          .pick("meeting_minutes.meeting_id")
      end
    end

    def purpose(input)
      return "repair" if input["repair_findings"] || input["recheck_after_repair"]
      return "retry" if @request["retry_of_id"]
      return "historical" if @request["trigger"] == "backfill"
      return "refresh" if @request["refresh"] || @request["trigger"] == "manual"

      "attestation"
    end

    def ensure_current!
      raise Error, "disabled" unless Config.enabled?
      @endeavor.reload
      raise Error, "completed" if @endeavor.completed?
      if @shared_group
        raise Error, "disabled" unless Config.shared_discovery?
        targets = @endeavor.organization.endeavors.eligible_for_history.order(:id)
        raise Error, "source_changed" unless @shared_group.fetch("targets") == SharedDiscovery.targets(targets)
      end
      @run.reload
      raise Error, "superseded" unless @run.status == "running"
      raise Error, "withdrawn" if @endeavor.history_withdrawn?
      if @run.requested_by && (@run.requested_by.reload.disabled_at.present? || !@run.requested_by.can?("manage_agendas"))
        raise Error, "forbidden"
      end
      if @run.agent_access_token_id
        token = AgentAccessToken.find_by(id: @run.agent_access_token_id)
        raise Error, "forbidden" unless token&.active?
      end
      raise Error, "source_changed" unless Sources.digest(Sources.new(@endeavor).manifest) == @run.fingerprint
    end

    def publish!(summary, meetings)
      ApplicationRecord.transaction do
        # Match attestation's minutes-before-Endeavor order when it records requests.
        minutes_ids = MinutesRevision.where(id: @run.manifest["revisions"].map { |source| source["id"] }).pluck(:meeting_minutes_id)
        MeetingMinutes.where(id: minutes_ids).order(:id).lock.load
        @endeavor.with_lock do
          ensure_current!
          payload = summary.merge("evidence" => meetings)
          covered_ids = meetings.pluck("revision_id")
          covered_manifest = @run.manifest.merge("revisions" => @run.manifest["revisions"].select { |source| covered_ids.include?(source["id"]) })
          edition = @endeavor.history_editions.create!(endeavor_history_run: @run, payload: payload,
            manifest: covered_manifest, sha256: Sources.digest(payload))
          meetings.each do |meeting|
            ids = meeting["facts"].flat_map { |fact| fact["source_ids"] }.uniq
            meeting["items"].each do |item|
              selected_ids = item["units"].map { |unit| unit["id"] } & ids
              next if selected_ids.empty?
              edition.source_links.create!(endeavor: @endeavor, minutes_revision_id: meeting["revision_id"], record_key: item["key"], source_ids: selected_ids)
            end
          end
          @endeavor.history_events.create!(action: "published", endeavor_history_run: @run,
            metadata: { "edition_id" => edition.id, "sha256" => edition.sha256, "actor" => "automatic" })
          @run.update!(status: "succeeded", finished_at: Time.current)
        end
      end
    end

    def finish_failure(category, details: nil)
      @endeavor.with_lock do
        @run.with_lock do
          return if @run.terminal?
          if category == "ambiguous" && details.present?
            @endeavor.history_events.create!(action: "discovery_ambiguity", endeavor_history_run: @run, metadata: details)
          end
          status = %w[completed source_changed superseded].include?(category) ? "superseded" : "failed"
          @run.update!(status: status, error_category: category, finished_at: Time.current)
        end
      end
    end
  end
end
