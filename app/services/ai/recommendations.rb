module Ai
  # Publish evidence per task. Being listed or cheaper alone is not a recommendation.
  class Recommendations
    TESTED = {
      "minutes" => [ "gpt-6.2-sol", "high" ],
      "shared_discovery" => [ "gpt-6.2-sol", "high" ],
      "verify_shared_discovery" => [ "gpt-6-astra", "high" ]
    }.freeze

    def initialize(settings, forecast, check, connection)
      @settings, @forecast, @check, @connection = settings, forecast, check, connection
    end

    def preview
      return unless @connection == :listed && !@check.review_stale?

      row = @forecast.astra_preview
      return unless row && row.difference.positive? && row.missing.zero?
      return unless comparable?(@forecast.models[row.stage], row.model)

      row
    end

    def saving
      return unless @connection == :listed && !@check.review_stale?

      TESTED.filter_map do |stage, (candidate, effort)|
        current = @forecast.models[stage]
        next if current == candidate || !comparable?(current, candidate)
        next unless @settings.configuration(stage)["reasoning"] == effort

        comparison = @forecast.compare(stage, candidate)
        comparison if comparison.difference.positive? && comparison.missing.zero?
      end.max_by(&:difference)
    end

    private

    def comparable?(current, candidate)
      pair = [ current, candidate ]
      (pair - @check.available).empty? && !pair.intersect?(@check.price_changes + @check.retirements.keys)
    end
  end
end
