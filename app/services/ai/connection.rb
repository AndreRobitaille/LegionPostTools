module Ai
  module Connection
    module_function

    def client(key, timeout:)
      OpenAI::Client.new(api_key: key, admin_api_key: nil, base_url: "https://api.openai.com/v1",
        log_level: :off, max_retries: 0, timeout: timeout)
    end

    def models(key)
      return if key.blank? || !key.match?(/\A[!-~]{12,512}\z/)

      client(key, timeout: 8).models.list.data&.map(&:id)&.compact
    rescue OpenAI::Errors::Error
      nil
    end
  end
end
