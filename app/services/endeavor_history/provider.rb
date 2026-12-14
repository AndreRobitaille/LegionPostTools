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

    attr_writer :configuration

    def call(stage:, input:, schema:)
      configuration = @configuration || AiSetting.for.configuration(stage)
      serialized = JSON.generate(self.class.wire_input(stage, input))
      raise Error, "input_limit" if serialized.bytesize > Config.max_input_bytes
      response = client.responses.create(
        model: configuration.fetch("model"), instructions: Prompt.instructions(stage, model: configuration.fetch("model")), input: serialized,
        reasoning: { effort: configuration.fetch("reasoning") },
        prompt_cache_options: { mode: :explicit },
        text: { format: { type: :json_schema, name: "endeavor_#{stage}", strict: true, schema: Schemas.provider_schema(stage, schema) }, verbosity: :low },
        tools: [], tool_choice: :none, store: false, truncation: :disabled,
        max_output_tokens: Config.max_output_tokens
      )
      metadata = Ai::Usage.from(response)
      yield metadata if block_given?
      raise Error, "incomplete" unless response.status.to_s == "completed"
      raise Error, "refusal" if response.output_text.blank?
      metadata.merge("data" => DiscoveryEncoding.decode(stage, JSON.parse(response.output_text)))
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
      @client || begin
        token = AiSetting.for.api_key
        raise Error, "configuration" if token.blank?
        Ai::Connection.client(token, timeout: 360)
      end
    end
  end
end
