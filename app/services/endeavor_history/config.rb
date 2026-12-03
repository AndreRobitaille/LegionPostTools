module EndeavorHistory
  module Config
    module_function

    def enabled? = ENV["ENDEAVOR_HISTORY_ENABLED"] == "1"
    def shared_discovery? = ENV["ENDEAVOR_HISTORY_SHARED_DISCOVERY_ENABLED"] == "1"
    def model_stage(stage) = stage&.sub("shared_discovery", "discovery")
    def model(stage = nil)
      default_stage = model_stage(stage)
      default = %w[summary verify_summary].include?(default_stage) ? "gpt-6.1-sol" : "gpt-6-astra"
      configured = ENV.fetch("OPENAI_ENDEAVOR_MODEL", default)
      stage_setting(stage, "MODEL", configured)
    end
    def max_input_bytes = Integer(ENV.fetch("ENDEAVOR_HISTORY_MAX_INPUT_BYTES", "180000"))
    def max_output_tokens = Integer(ENV.fetch("ENDEAVOR_HISTORY_MAX_OUTPUT_TOKENS", "24000"))
    def max_calls = Integer(ENV.fetch("ENDEAVOR_HISTORY_MAX_CALLS", "40"))
    def daily_token_budget = Integer(ENV.fetch("ENDEAVOR_HISTORY_DAILY_TOKEN_BUDGET", "500000"))
    def reasoning(stage)
      default = stage == "summary" && model(stage) == "gpt-6-astra" ? "medium" : "high"
      value = stage_setting(stage, "REASONING", default)
      raise Error, "configuration" unless %w[low medium high xhigh max].include?(value)
      value
    end

    def signature
      stages = %w[discovery verify_discovery shared_discovery verify_shared_discovery summary verify_summary]
      { "model" => model, "reasoning" => stages.index_with { |stage| reasoning(stage) },
        "models" => stages.index_with { |stage| model(stage) },
        "prompt_version" => Prompt::VERSION, "prompt_digest" => Prompt.digest, "normalization_version" => SourceDocument::VERSION }
    end

    def stage_setting(stage, setting, default)
      return default unless stage

      ENV.fetch("OPENAI_ENDEAVOR_#{stage.upcase}_#{setting}") do
        ENV.fetch("OPENAI_ENDEAVOR_#{model_stage(stage).upcase}_#{setting}", default)
      end
    end

    def stage_signature(stage)
      schema = Schemas.provider_schema(stage)
      { "model" => model(stage), "reasoning" => reasoning(stage), "instructions_sha256" => Digest::SHA256.hexdigest(Prompt.instructions(stage)),
        "schema_sha256" => Sources.digest(schema) }
    end
  end
end
