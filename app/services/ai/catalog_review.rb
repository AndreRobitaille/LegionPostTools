require "net/http"

module Ai
  # Public documents are advisory. Never install rates or models from a web response.
  class CatalogReview
    def self.call
      pricing = read("pricing")
      notices = read("deprecations")
      return unless pricing && notices

      new.review(pricing, notices)
    end

    def self.read(page)
      uri = URI("https://developers.openai.com/api/docs/#{page}.md")
      Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 5, read_timeout: 8, max_retries: 0) do |http|
        http.request(Net::HTTP::Get.new(uri)) do |response|
          return unless response.is_a?(Net::HTTPSuccess)

          body = +""
          response.read_body do |part|
            body << part
            return if body.bytesize > 2.megabytes
          end
          return body if body.force_encoding("UTF-8").valid_encoding?
        end
      end
    rescue Timeout::Error, IOError, SystemCallError, SocketError, OpenSSL::SSL::SSLError, Net::ProtocolError, Net::HTTPBadResponse
      nil
    end

    def review(pricing, notices)
      table = pricing.split(/^### Standard pricing data\s*$/i, 2).last.to_s.lines.drop_while(&:blank?).take_while { |line| line.start_with?("|") }
      return unless pricing.include?("### Standard pricing data") && table.first&.include?("Short context 30m write") &&
        table.first.include?("Long context input") && notices.include?("Shutdown date") && notices.include?("Affected model")

      rows = table.drop(2).map { |line| line.split("|").drop(1).map(&:strip) }.index_by(&:first)
      return if (rows.keys & Pricing::RATES.keys).empty?

      changed = Pricing::RATES.filter_map do |model, prices|
        input, cached, write, output = prices.map(&:to_d)
        expected = [ input, output, cached, write, input * 2, output * 1.5.to_d, cached * 2, write * 2 ]
        actual = rows[model]&.values_at(1, 2, 3, 4, 6, 7, 8, 9)&.map { |s| BigDecimal(s.to_s.delete_prefix("$"), exception: false) }
        model unless actual == expected
      end
      retirements = {}
      notices.each_line do |line|
        next unless line.start_with?("|")

        _, date, affected = line.split("|", 4)
        next unless affected
        ids = affected.scan(/`([^`]+)`/).flatten & Pricing::RATES.keys
        next if ids.empty?

        shutdown = Date.strptime(date.delete("*").strip, "%b %e, %Y")
        ids.each { |id| retirements[id] = shutdown.iso8601 }
      end
      { price_changes: changed, retirements: }
    rescue Date::Error
      nil
    end
  end
end
