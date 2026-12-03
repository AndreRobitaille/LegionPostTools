module MinutesDraftProviders
  Pending = Data.define(:provider_response_id, :provider_request_id) do
    def run_attributes = to_h.compact_blank
  end
end
