module MinutesDraftProviders
  class Openai
    MODEL = ENV.fetch("OPENAI_MINUTES_MODEL", "gpt-6-astra")
    REASONING_EFFORT = ENV.fetch("OPENAI_MINUTES_REASONING_EFFORT", "high")
    TEXT_VERBOSITY = ENV.fetch("OPENAI_MINUTES_TEXT_VERBOSITY", "medium")
    TIMEOUT_SECONDS = Integer(ENV.fetch("OPENAI_MINUTES_TIMEOUT_SECONDS", "60"))
    PROVIDER = "openai"

    def initialize(client: nil)
      @client = client
    end

    def draft(input:, schema:, safety_identifier:)
      with_provider_errors do
        response = client.responses.create(
          model: MODEL,
          instructions: MinutesDrafting::Prompt::DEVELOPER_PROMPT,
          input: input,
          reasoning: { effort: REASONING_EFFORT },
          prompt_cache_options: { mode: :explicit },
          text: {
            format: {
              type: :json_schema,
              name: "minutes_draft_suggestions",
              strict: true,
              schema: schema
            },
            verbosity: TEXT_VERBOSITY.to_sym
          },
          tools: [],
          tool_choice: :none,
          background: true,
          store: false,
          truncation: :disabled,
          max_output_tokens: 20_000,
          safety_identifier: safety_identifier
        )
        result_for(response)
      end
    end

    def retrieve(response_id:)
      with_provider_errors do
        response = client.responses.retrieve(response_id)
        validate_response_id!(response, response_id)

        result_for(response)
      end
    end

    def cancel(response_id:)
      with_provider_errors do
        response = client.responses.cancel(response_id)
        validate_response_id!(response, response_id)
        response_reference(response).merge(response_metadata(response))
      end
    end

    private

    def validate_response_id!(response, expected_id)
      return if response.id == expected_id

      raise Error.new(category: "invalid_output", request_id: response._request_id,
        run_attributes: { provider_response_id: expected_id })
    end

    def result_for(response)
      metadata = response_reference(response)
      status = response.status
      if response.id.present? && status.in?([ :queued, :in_progress ])
        return Pending.new(provider_response_id: response.id, provider_request_id: response._request_id)
      end

      metadata.merge!(response_metadata(response))
      raise Error.new(category: "invalid_output", run_attributes: metadata) if response.id.blank?
      raise Error.new(category: "incomplete", run_attributes: metadata) unless status == :completed

      Result.new(data: parse_output(response, metadata), run_attributes: metadata)
    rescue OpenAI::Errors::ConversionError
      raise Error.new(category: "invalid_output", run_attributes: metadata || {}), cause: nil
    end

    def parse_output(response, metadata)
      content = response.output_text
      raise Error.new(category: "refusal", run_attributes: metadata) if content.blank?

      JSON.parse(content)
    rescue JSON::ParserError, NoMethodError
      # The SDK output helper iterates response and message arrays directly.
      raise Error.new(category: "invalid_output", run_attributes: metadata), cause: nil
    end

    def response_reference(response)
      { provider_response_id: response.id.presence, provider_request_id: response._request_id.presence }.compact
    end

    def response_metadata(response)
      usage = response.usage
      input_details = usage&.input_tokens_details
      {
        provider_status: safe_code(response.status, OpenAI::Responses::ResponseStatus),
        provider_terminal_reason: terminal_reason(response),
        model: response.model.to_s.presence,
        input_tokens: usage&.input_tokens,
        output_tokens: usage&.output_tokens,
        reasoning_tokens: usage&.output_tokens_details&.reasoning_tokens,
        cached_input_tokens: input_details&.cached_tokens,
        cache_write_tokens: input_details&.cache_write_tokens,
        total_tokens: usage&.total_tokens
      }.compact
    end

    def terminal_reason(response)
      case response.status
      when :incomplete
        safe_code(response.incomplete_details&.reason, OpenAI::Responses::Response::IncompleteDetails::Reason)
      when :failed
        safe_code(response.error&.code, OpenAI::Responses::ResponseError::Code)
      end
    end

    def safe_code(value, codes)
      value.to_s if codes.values.include?(value)
    end

    def with_provider_errors
      yield
    rescue OpenAI::Errors::ConversionError
      raise Error.new(category: "invalid_output")
    rescue OpenAI::Errors::APITimeoutError => error
      raise Error.new(category: "timeout", request_id: error.request_id, retryable: true)
    rescue OpenAI::Errors::APIConnectionError, OpenAI::Errors::InternalServerError => error
      raise Error.new(category: "provider_error", request_id: error.request_id, retryable: true)
    rescue OpenAI::Errors::RateLimitError => error
      raise Error.new(category: "rate_limit", request_id: error.request_id)
    rescue OpenAI::Errors::AuthenticationError, OpenAI::Errors::PermissionDeniedError => error
      raise Error.new(category: "configuration", request_id: error.request_id)
    rescue OpenAI::Errors::APIError => error
      raise Error.new(category: "provider_error", request_id: error.request_id)
    end

    def client
      @client ||= begin
        token = Rails.application.credentials.openai_access_token.presence || ENV["OPENAI_ACCESS_TOKEN"].presence || ENV["OPENAI_API_KEY"].presence
        raise Error.new(category: "configuration") if token.blank?

        OpenAI::Client.new(api_key: token, log_level: :off, max_retries: 0, timeout: TIMEOUT_SECONDS)
      end
    end
  end
end
