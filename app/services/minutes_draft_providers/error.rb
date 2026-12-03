module MinutesDraftProviders
  class Error < StandardError
    attr_reader :category, :run_attributes

    def initialize(category:, request_id: nil, run_attributes: {}, retryable: false)
      @category = category
      @run_attributes = { provider_request_id: request_id }.compact.merge(run_attributes)
      @retryable = retryable
      super("Minutes drafting provider failed: #{category}")
    end

    def retryable? = @retryable
  end
end
