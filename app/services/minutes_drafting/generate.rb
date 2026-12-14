module MinutesDrafting
  class Generate
    GENERATION_TIMEOUT_SECONDS = Integer(ENV.fetch("MINUTES_DRAFT_GENERATION_TIMEOUT_SECONDS", "1800"))

    DraftFailed = Class.new(StandardError) do
      attr_reader :run

      def initialize(run)
        @run = run
        super("Minutes draft generation failed")
      end
    end

    def self.prepare(minutes:, requester:, retry_of: nil)
      new(minutes:, requester:, provider: nil, retry_of:).prepare
    end

    def self.call(minutes: nil, requester: nil, run: nil, provider: MinutesDraftProviders::Openai.new)
      minutes ||= run&.meeting_minutes
      requester ||= run&.requested_by
      new(minutes:, requester:, provider:, retry_of: nil).call(run:)
    end

    def initialize(minutes:, requester:, provider:, retry_of: nil)
      @minutes = minutes
      @requester = requester
      @provider = provider
      @retry_of = retry_of
    end

    def prepare
      validate_source!
      source_document = SourceDocument.new(transcript.source_text)
      create_run!(source_document)
    rescue MinutesDraftProviders::Error, MeetingTranscript::SourcePurgedError, ArgumentError
      fail_run!(nil, category: "source_unavailable")
    end

    def call(run: nil)
      if run
        run.reload
        minutes.reload
      end
      return run if run && !run.pending? && !run.running?
      raise MinutesDraftProviders::Error.new(category: "timeout") if deadline_exceeded?(run)

      validate_source!
      source_document = SourceDocument.new(transcript.source_text)
      validate_run_source!(run) if run
      run ||= create_run!(source_document)
      return run unless begin_run!(run)

      result = if run.provider_response_id.present?
        provider.retrieve(response_id: run.provider_response_id)
      else
        submit(run, source_document)
      end
      persist_provider_metadata!(run, result.run_attributes)
      raise MinutesDraftProviders::Error.new(category: "timeout") if deadline_exceeded?(run)

      persist_result!(run, result, source_document) unless result.is_a?(MinutesDraftProviders::Pending)
      run
    rescue AiAttempt::Declined => error
      fail_run!(run, category: error.message)
    rescue MinutesDraftProviders::Error => error
      return run if retry_poll?(run, error)

      fail_run!(run, category: error.category, provider_metadata: error.run_attributes)
    rescue MeetingTranscript::SourcePurgedError, ArgumentError
      fail_run!(run, category: "source_unavailable")
    rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotFound, KeyError, TypeError, RangeError
      fail_run!(run, category: "invalid_output")
    end

    private

    attr_reader :minutes, :requester, :provider, :retry_of

    def transcript = minutes.meeting.transcript

    def validate_source!
      raise MinutesDraftProviders::Error.new(category: "source_unavailable") unless minutes.editable?
      raise MinutesDraftProviders::Error.new(category: "source_unavailable") unless transcript&.source_available?
    end

    def submit(run, source_document)
      input = Prompt.input(minutes:, source_document:)
      schema = Prompt.schema
      AiAttempt.reserve!(organization: minutes.organization, workflow: "minutes", stage: "minutes", meeting_id: minutes.meeting_id,
        actor_id: run.requested_by_id, source_id: run.id, purpose: run.retry_of_id ? "retry" : "meeting",
        model: run.model, reasoning: run.reasoning_effort,
        input_bound: input.bytesize + Prompt::DEVELOPER_PROMPT.bytesize + JSON.generate(schema).bytesize,
        output_bound: MinutesDraftProviders::Openai::MAX_OUTPUT_TOKENS).check!
      provider.draft(input:, schema:, model: run.model, reasoning: run.reasoning_effort,
        safety_identifier: Digest::SHA256.hexdigest("legion-minutes-user:#{requester.id}"))
    end

    def create_run!(source_document)
      configuration = AiSetting.for(minutes.organization).configuration("minutes")
      minutes.draft_runs.create!(
        meeting_transcript: transcript,
        requested_by: requester,
        provider: MinutesDraftProviders::Openai::PROVIDER,
        model: configuration.fetch("model"),
        reasoning_effort: configuration.fetch("reasoning"),
        text_verbosity: MinutesDraftProviders::Openai::TEXT_VERBOSITY,
        prompt_version: Prompt::VERSION,
        prompt_sha256: Prompt.sha256,
        schema_version: Prompt::SCHEMA_VERSION,
        source_sha256: transcript.sha256_digest,
        source_line_count: source_document.lines.length,
        retry_of: retry_of,
        status: "pending"
      )
    end

    def validate_run_source!(run)
      source_matches = run.meeting_minutes == minutes &&
        run.meeting_transcript == transcript &&
        run.source_sha256 == transcript.sha256_digest
      raise MinutesDraftProviders::Error.new(category: "source_unavailable") unless source_matches
    end

    def begin_run!(run)
      run.with_lock do
        return false unless run.pending? || (run.running? && run.provider_response_id.present?)

        unless run.prompt_sha256 == Prompt.sha256 && run.schema_version == Prompt::SCHEMA_VERSION
          raise MinutesDraftProviders::Error.new(category: "draft_version_changed")
        end

        run.update!(status: "running", started_at: Time.current) if run.pending?
      end
      true
    end

    def persist_provider_metadata!(run, provider_metadata)
      run.with_lock do
        return unless run.running? && run.provider_status.nil?

        run.update!(provider_metadata)
        AiAttempt.draft(run)&.record!(provider_metadata, status: "pending")
      end
    end

    def persist_result!(run, result, source_document)
      raise TypeError unless result.data.is_a?(Hash)

      suggestions = result.data.fetch("suggestions")
      raise TypeError unless suggestions.is_a?(Array)

      minutes.with_lock do
        run.with_lock do
          return unless run.running?

          validate_source!
          validate_run_source!(run)
          suggestions.each { |attributes| persist_suggestion!(run, attributes, source_document) }
          AiAttempt.draft(run)&.record!({}, status: "succeeded")
          run.update!(
            status: "succeeded",
            completed_at: Time.current
          )
        end
      end
    end

    def persist_suggestion!(run, attributes, source_document)
      raise TypeError unless attributes.is_a?(Hash)

      kind = attributes.fetch("kind")
      target_id = attributes.fetch("target_id")
      start_line = Integer(attributes.fetch("source_start_line"))
      end_line = Integer(attributes.fetch("source_end_line"))
      raise RangeError unless (1..source_document.lines.length).cover?(start_line)
      raise RangeError unless (start_line..source_document.lines.length).cover?(end_line)

      targets = targets_for(kind, target_id)
      source_item = source_item_for(attributes["source_agenda_item_id"])
      if kind == "endeavor_proposal"
        item = targets.fetch(:minutes_item)
        raise TypeError if item.endeavor_id.present?
        raise TypeError if source_item && source_item.id != item.source_dated_agenda_item_id
        raise TypeError if run.suggestions.exists?(kind: kind, minutes_item: item)
      end
      endeavor = suggested_endeavor_for(kind, attributes.fetch("endeavor_id"))
      payload = payload_for(kind, attributes, endeavor: endeavor)

      run.suggestions.create!(
        **targets,
        source_dated_agenda_item: source_item,
        kind: kind,
        payload: payload,
        source_start_line: start_line,
        source_end_line: end_line,
        confidence: attributes.fetch("confidence"),
        missing_facts: clean_array(attributes.fetch("missing_facts"))
      )
    end

    def targets_for(kind, target_id)
      id = Integer(target_id)
      case kind
      when "item_summary", "outcome", "endeavor_proposal"
        { minutes_item: minutes.items.find(id) }
      when "attendance"
        { minutes_attendance_entry: minutes.attendance_entries.find(id) }
      when "additional_item"
        { minutes_section: minutes.sections.find(id) }
      else
        raise KeyError, "Unknown suggestion kind"
      end
    end

    def source_item_for(id)
      return if id.nil?

      meeting = minutes.meeting
      meeting.dated_agenda&.dated_agenda_items&.find(Integer(id)) || raise(ActiveRecord::RecordNotFound)
    end

    def payload_for(kind, attributes, endeavor:)
      case kind
      when "item_summary"
        { "body" => clean_required(attributes["body"], 8_000) }
      when "outcome"
        {
          "kind" => required_member(attributes["outcome_kind"], MinutesOutcome::KINDS),
          "text" => clean_required(attributes["body"], 4_000),
          "disposition" => required_member(attributes["disposition"], MinutesOutcome::DISPOSITIONS),
          "mover_name" => clean_optional(attributes["mover_name"], 200),
          "seconder_name" => clean_optional(attributes["seconder_name"], 200),
          "vote_summary" => clean_optional(attributes["vote_summary"], 500)
        }
      when "attendance"
        { "status" => required_member(attributes["attendance_status"], MinutesAttendanceEntry::STATUSES) }
      when "additional_item"
        {
          "title" => clean_required(attributes["title"], 300),
          "body" => clean_required(attributes["body"], 8_000),
          "endeavor_id" => endeavor&.id,
          "endeavor_title" => endeavor&.title
        }
      when "endeavor_proposal"
        {
          "title" => endeavor&.title || clean_required(attributes["title"], 300),
          "body" => endeavor ? endeavor.summary.to_s : clean_required(attributes["body"], 4_000),
          "endeavor_id" => endeavor&.id,
          "reason" => clean_required(attributes["endeavor_reason"], 2_000)
        }
      end
    end

    def suggested_endeavor_for(kind, id)
      return if id.nil?
      raise TypeError unless kind.in?(%w[additional_item endeavor_proposal])

      Prompt.available_endeavors(minutes).find(Integer(id))
    end

    def clean_required(value, maximum)
      cleaned = value.to_s.strip
      raise TypeError if cleaned.blank? || cleaned.length > maximum

      cleaned
    end

    def clean_optional(value, maximum)
      return if value.nil?

      cleaned = value.to_s.strip
      raise TypeError if cleaned.length > maximum

      cleaned.presence
    end

    def clean_array(values)
      raise TypeError unless values.is_a?(Array)

      values.first(20).map { |value| clean_required(value, 500) }
    end

    def required_member(value, allowed)
      value.to_s.in?(allowed) ? value.to_s : raise(TypeError)
    end

    def deadline_exceeded?(run)
      run&.started_at && run.started_at <= GENERATION_TIMEOUT_SECONDS.seconds.ago
    end

    def retry_poll?(run, error)
      run&.running? && run.provider_response_id.present? && error.retryable? && !deadline_exceeded?(run)
    end

    def cancel_response(run)
      return unless run&.running? && run.provider_response_id.present? && run.provider_status.nil?

      provider.cancel(response_id: run.provider_response_id)
    rescue MinutesDraftProviders::Error
      # Cancellation is best effort; preserve the original safe failure and response ID.
    end

    def fail_run!(run, category:, provider_metadata: {})
      cancellation = cancel_response(run) if category.in?(%w[timeout source_unavailable draft_version_changed])
      run&.with_lock do
        return run unless run.pending? || run.running?

        metadata = run.provider_status.nil? ? provider_metadata.merge(cancellation || {}) : {}
        AiAttempt.draft(run)&.record!(metadata, status: "failed", reason: category)
        run.update_columns(
          **metadata,
          status: "failed",
          error_category: category,
          completed_at: Time.current,
          updated_at: Time.current
        )
      end
      raise DraftFailed, run
    end
  end
end
