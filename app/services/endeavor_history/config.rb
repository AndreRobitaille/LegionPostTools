module EndeavorHistory
  module Config
    module_function

    def enabled? = ENV["ENDEAVOR_HISTORY_ENABLED"] == "1" && !AiSetting.for.paused.include?("history")
    def shared_discovery? = ENV["ENDEAVOR_HISTORY_SHARED_DISCOVERY_ENABLED"] == "1"
    def model_stage(stage) = stage&.sub("shared_discovery", "discovery")
    def model(stage = nil)
      stage ? AiSetting.for.configuration(stage).fetch("model") : deployment_model(nil)
    end

    def deployment_model(stage)
      default = case stage
      when "summary", "verify_summary" then "gpt-6.1-sol"
      when "shared_discovery" then "gpt-6-astra"
      else Astra63::MODEL
      end
      configured = ENV.fetch("OPENAI_ENDEAVOR_MODEL", default)
      stage_setting(stage, "MODEL", configured)
    end

    def max_input_bytes = Integer(ENV.fetch("ENDEAVOR_HISTORY_MAX_INPUT_BYTES", "180000"))
    def max_output_tokens = Integer(ENV.fetch("ENDEAVOR_HISTORY_MAX_OUTPUT_TOKENS", "24000"))
    def max_calls = Integer(ENV.fetch("ENDEAVOR_HISTORY_MAX_CALLS", "40"))
    def daily_token_budget = Integer(ENV.fetch("ENDEAVOR_HISTORY_DAILY_TOKEN_BUDGET", "500000"))
    def reasoning(stage) = AiSetting.for.configuration(stage).fetch("reasoning")

    def deployment_reasoning(stage)
      default = if Astra63::PROMPTS.key?(stage) && deployment_model(stage) == Astra63::MODEL
        Astra63::EFFORT
      elsif stage == "summary" && deployment_model(stage) == "gpt-6-astra"
        "medium"
      else
        "high"
      end
      value = stage_setting(stage, "REASONING", default)
      raise Error, "configuration" unless %w[low medium high xhigh max].include?(value)
      value
    end

    def signature
      stages = %w[discovery verify_discovery shared_discovery verify_shared_discovery summary verify_summary]
      settings = AiSetting.for
      configurations = stages.index_with { |stage| settings.configuration(stage) }
      { "model" => model, "reasoning" => configurations.transform_values { |choice| choice.fetch("reasoning") },
        "models" => configurations.transform_values { |choice| choice.fetch("model") },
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
      choice = AiSetting.for.configuration(stage)
      instructions = Prompt.instructions(stage, model: choice.fetch("model"))
      choice.merge("instructions_sha256" => Digest::SHA256.hexdigest(instructions), "schema_sha256" => Sources.digest(schema))
    end
  end
end
