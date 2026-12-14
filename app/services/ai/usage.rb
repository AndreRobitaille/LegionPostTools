module Ai
  module Usage
    def self.from(response)
      usage = response.try(:usage)
      details = usage&.input_tokens_details
      {
        "model" => response.try(:model), "request_id" => response.try(:_request_id), "response_id" => response.try(:id),
        "input_tokens" => usage&.input_tokens, "output_tokens" => usage&.output_tokens, "total_tokens" => usage&.total_tokens,
        "cached_input_tokens" => details&.cached_tokens, "cache_write_tokens" => details&.cache_write_tokens,
        "reasoning_tokens" => usage&.output_tokens_details&.reasoning_tokens
      }.compact
    end
  end
end
