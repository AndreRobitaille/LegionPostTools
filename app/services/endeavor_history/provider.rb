module EndeavorHistory
  class Provider
    def self.wire_input(stage, input)
      if stage.in?(%w[verify_discovery verify_shared_discovery]) && input.key?("candidate")
        input.merge("candidate" => DiscoveryEncoding.encode(stage.delete_prefix("verify_"), input.fetch("candidate")))
      else
        input
      end
    end

    def initialize(client: nil)
      @client = client
    end

    def call(stage:, input:, schema:)
      serialized = JSON.generate(self.class.wire_input(stage, input))
      raise Error, "input_limit" if serialized.bytesize > Config.max_input_bytes
      response = client.responses.create(
        model: Config.model(stage), instructions: Prompt.instructions(stage), input: serialized,
        reasoning: { effort: Config.reasoning(stage) },
        prompt_cache_options: { mode: :explicit },
        text: { format: { type: :json_schema, name: "endeavor_#{stage}", strict: true, schema: Schemas.provider_schema(stage, schema) }, verbosity: :low },
        tools: [], tool_choice: :none, store: false, truncation: :disabled,
        max_output_tokens: Config.max_output_tokens
      )
      raise Error, "incomplete" unless response.status.to_s == "completed"
      raise Error, "refusal" if response.output_text.blank?
      { "data" => DiscoveryEncoding.decode(stage, JSON.parse(response.output_text)), "model" => response.model,
        "request_id" => response._request_id, "response_id" => response.id,
        "input_tokens" => response.usage&.input_tokens.to_i, "output_tokens" => response.usage&.output_tokens.to_i,
        "total_tokens" => response.usage&.total_tokens.to_i,
        "cached_input_tokens" => response.usage&.input_tokens_details&.cached_tokens.to_i,
        "cache_write_tokens" => response.usage&.input_tokens_details&.cache_write_tokens.to_i,
        "reasoning_tokens" => response.usage&.output_tokens_details&.reasoning_tokens.to_i }
    rescue JSON::ParserError, OpenAI::Errors::ConversionError
      raise Error, "invalid_output"
    rescue OpenAI::Errors::APITimeoutError
      raise Error, "timeout"
    rescue OpenAI::Errors::RateLimitError
      raise Error, "rate_limit"
    rescue OpenAI::Errors::AuthenticationError, OpenAI::Errors::PermissionDeniedError
      raise Error, "configuration"
    rescue OpenAI::Errors::APIError
      raise Error, "provider_error"
    end

    private

    def client
      @client ||= begin
        token = Rails.application.credentials.openai_access_token.presence || ENV["OPENAI_ACCESS_TOKEN"].presence || ENV["OPENAI_API_KEY"].presence
        raise Error, "configuration" if token.blank?
        OpenAI::Client.new(api_key: token, log_level: :off, max_retries: 0, timeout: 360)
      end
    end
  end
end
