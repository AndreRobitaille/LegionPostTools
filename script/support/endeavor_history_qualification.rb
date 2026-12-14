require_relative "endeavor_history_comparison"
require_relative "endeavor_history_qualification_cases"

module EndeavorHistoryComparison
  class Qualification
    class StagePipeline < Pipeline
      def extract(input)
        generate_verified("shared_discovery", input, EndeavorHistory::Schemas.shared_discovery, reuse: false) do |data|
          EndeavorHistory::Validate.shared_discovery!(data, input)
        end
      end

      def search(input)
        generate_verified("discovery", input, EndeavorHistory::Schemas.discovery, reuse: false) do |data|
          EndeavorHistory::Validate.discovery!(data, input.fetch("source"))
        end
      end

      def compose_accounts(input)
        generate_verified("summary", input, EndeavorHistory::Schemas.summary, reuse: false) do |data|
          EndeavorHistory::Validate.summary!(data, input.fetch("meetings"), account_revision_ids: input.fetch("account_revision_ids"))
        end
      end
    end

    CURRENT_EXTRACTOR = "gpt-6-astra"
    CURRENT_WRITER = "gpt-6.1-sol"
    ASTRA = "gpt-6.2-astra"
    SOL = "gpt-6.2-sol"

    MinutesTransport = Data.define(:client, :ledger, :model, :output_cap) do
      def responses = self

      def create(**parameters)
        ledger.call(client.responses, parameters.merge(model: model, background: false, max_output_tokens: output_cap))
      end
    end

    def initialize(snapshot:, ledger:, provider: Provider.new(ledger: ledger))
      @snapshot = snapshot
      @ledger = ledger
      @provider = provider
      @cases = QualificationCases.new(snapshot)
      @pipeline = StagePipeline.new(snapshot: snapshot, target: snapshot.fetch("targets").first, provider: provider, shared: {})
    end

    def discovery
      input = { "attestation_group_id" => "synthetic-qualification", "source" => @snapshot.fetch("documents").first,
        "endeavors" => @snapshot.fetch("targets"), "catalog" => @snapshot.fetch("catalog") }
      [ [ CURRENT_EXTRACTOR, "high" ], [ SOL, "medium" ], [ SOL, "high" ], [ ASTRA, "high" ] ].each do |model, effort|
        benchmark("discovery/#{model}/#{effort}", cap: 6_000,
          profiles: { "discovery" => [ model, effort ], "verify_discovery" => [ CURRENT_EXTRACTOR, "high" ] }) do
          @pipeline.extract(input)
        end
      end
    end

    def astra_review
      target = @snapshot.fetch("targets").first
      source = @snapshot.fetch("documents").first.merge("target_endeavor_id" => target.fetch("id"))
      search = { "endeavor" => target.slice("id", "title", "summary"), "catalog" => @snapshot.fetch("catalog"),
        "guidance" => target.fetch("guidance"), "source" => source, "identity_version" => target.slice("guidance_id", "generation") }
      [ CURRENT_EXTRACTOR, "gpt-6.3-astra", SOL ].each do |model|
        { "verify_discovery" => @cases.discovery_verification, "verify_clean" => @cases.clean_verification }.each do |label, input|
          EndeavorHistory::Validate.shared_discovery!(input.fetch("candidate"), input)
          benchmark("#{label}/#{model}/high/dec14", cap: 4_000, profiles: { "verify_shared_discovery" => [ model, "high" ] }) do
            verify("verify_shared_discovery", input)
          end
        end
        benchmark("full_search/#{model}/high/dec14", cap: 6_000,
          profiles: { "discovery" => [ model, "high" ], "verify_discovery" => [ CURRENT_EXTRACTOR, "high" ] }) do
          @pipeline.search(search)
        end
      end
    end

    def verification
      input = @cases.discovery_verification
      EndeavorHistory::Validate.shared_discovery!(input.fetch("candidate"), input)
      [ CURRENT_EXTRACTOR, ASTRA, SOL ].each do |model|
        benchmark("verify_discovery/#{model}/high", cap: 4_000, profiles: { "verify_discovery" => [ model, "high" ] }) do
          verify("verify_shared_discovery", input)
        end
      end
    end

    def summary = summary_trials("summary", "verify_summary")

    def summary_recheck = summary_trials("summary_recheck", "verify_summary_recheck")

    def summary_trials(writer_label, checker_label)
      input = @cases.summary_input
      [ [ CURRENT_WRITER, "high" ], [ SOL, "high" ], [ SOL, "medium" ] ].each do |model, effort|
        benchmark("#{writer_label}/#{model}/#{effort}", cap: 4_000,
          profiles: { "summary" => [ model, effort ], "verify_summary" => [ CURRENT_WRITER, "high" ] }) do
          @pipeline.compose_accounts(input)
        end
      end

      seeded = @cases.summary_verification
      EndeavorHistory::Validate.summary!(seeded.fetch("candidate"), seeded.fetch("meetings"), account_revision_ids: seeded.fetch("account_revision_ids"))
      [ CURRENT_WRITER, SOL ].each do |model|
        benchmark("#{checker_label}/#{model}/high", cap: 4_000, profiles: { "verify_summary" => [ model, "high" ] }) do
          verify("verify_summary", seeded)
        end
      end
    end
    private :summary_trials

    def minutes = minutes_trials([ MinutesDraftProviders::Openai::MODEL, ASTRA, SOL ].uniq, "minutes")

    def minutes_baseline_recheck = minutes_trials([ MinutesDraftProviders::Openai::MODEL ], "minutes_retry")

    def minutes_long = minutes_trials([ SOL ], "minutes_long", input: @cases.long_minutes_input)

    def minutes_trials(models, label, input: @cases.minutes_input)
      token = Rails.application.credentials.openai_access_token.presence || ENV["OPENAI_ACCESS_TOKEN"].presence || ENV["OPENAI_API_KEY"].presence
      raise MinutesDraftProviders::Error.new(category: "configuration") if token.blank?

      client = OpenAI::Client.new(api_key: token, log_level: :off, max_retries: 0, timeout: 180)
      cap = 6_000
      models.each do |model|
        benchmark("#{label}/#{model}/#{MinutesDraftProviders::Openai::REASONING_EFFORT}", cap: cap, profiles: {}) do
          transport = MinutesTransport.new(client, @ledger, model, cap)
          provider = MinutesDraftProviders::Openai.new(client: transport)
          result = provider.draft(input: JSON.generate(input), schema: MinutesDrafting::Prompt.schema,
            safety_identifier: Digest::SHA256.hexdigest("legion-synthetic-minutes-qualification"))
          { "suggestions" => result.data.fetch("suggestions"), "usage" => result.run_attributes }
        end
      end
    end
    private :minutes_trials

    private

    def verify(stage, input)
      @provider.call(stage: stage, input: input, schema: EndeavorHistory::Schemas.verification).fetch("data")
    end

    def benchmark(label, cap:, profiles:)
      existing = @ledger.state.fetch("runs")[label]
      raise "Label already recorded: #{label}" if existing && !@ledger.resume
      return if existing && existing["status"] != "running"

      @ledger.label = label
      settings = { "ENDEAVOR_HISTORY_MAX_OUTPUT_TOKENS" => cap.to_s }
      profiles.each do |stage, (model, effort)|
        settings["OPENAI_ENDEAVOR_#{stage.upcase}_MODEL"] = model
        settings["OPENAI_ENDEAVOR_#{stage.upcase}_REASONING"] = effort
      end
      prior = ENV.to_h.slice(*settings.keys)
      ENV.update(settings)
      signature = EndeavorHistory::Config.signature
      profiles.each do |stage, (model, effort)|
        raise "Unexpected active configuration for #{stage}" unless signature["models"][stage] == model && signature["reasoning"][stage] == effort
      end
      row = { "status" => "running", "configuration" => signature, "max_output_tokens" => cap,
        "fixture_sha256" => EndeavorHistory::Sources.digest(@snapshot) }
      if existing && existing != row
        row = nil
        raise "Interrupted trial configuration changed: #{label}"
      end
      @ledger.record_run(label, row)
      row["data"] = yield
      row["status"] = "succeeded"
    rescue EndeavorHistory::Error, MinutesDraftProviders::Error => error
      row.merge!("status" => "failed", "error" => error.category)
      raise if %w[evaluation_budget configuration rate_limit provider_error].include?(error.category)
    ensure
      if row
        @ledger.record_run(label, row)
        puts({ event: "trial", label: label, status: row["status"], error: row["error"] }.to_json)
      end
      settings&.each_key { |key| ENV[key] = prior[key] } if prior
    end
  end
end
