module Ai
  module Pricing
    # Standard USD per million tokens. Retain the actual schedule on every attempt.
    RATES = {
      "gpt-6.3-astra" => %w[8 0.40 10 40],
      "gpt-6-astra" => %w[10 1 12.50 50],
      "gpt-6.1-sol" => %w[2 0.10 2.50 10],
      "gpt-6.2-sol" => %w[2 0.10 2.50 10],
      "gpt-6.2-astra" => %w[8 0.40 10 40],
      "gpt-6.1-terra" => %w[1 0.05 1.25 5]
    }.freeze

    module_function

    def selectable(stage)
      return RATES.keys if EndeavorHistory::Astra63::PROMPTS.key?(stage)

      RATES.keys - [ EndeavorHistory::Astra63::MODEL ]
    end

    def reprice(attempt, model)
      estimate(rates(model), input: attempt.input_tokens, output: attempt.output_tokens,
        cached: attempt.cached_input_tokens, write: attempt.cache_write_tokens)
    end

    def rates(model)
      prices = RATES[model.to_s.sub(/-\d{4}-\d\d-\d\d\z/, "")]
      return {} unless prices

      %w[input cached write output].zip(prices).to_h.merge("threshold" => 272_000, "input_multiplier" => "2", "output_multiplier" => "1.5")
    end

    def estimate(rates, input:, output:, cached: nil, write: nil)
      return if rates.empty? || !input || !output
      return if [ input, output, cached, write ].compact.any?(&:negative?)
      return if cached.to_i + write.to_i > input

      ordinary = input - cached.to_i - write.to_i
      incoming = ordinary * rates.fetch("input").to_d + cached.to_i * rates.fetch("cached").to_d + write.to_i * rates.fetch("write").to_d
      outgoing = output * rates.fetch("output").to_d
      if input > rates.fetch("threshold")
        incoming *= rates.fetch("input_multiplier").to_d
        outgoing *= rates.fetch("output_multiplier").to_d
      end
      (incoming + outgoing) / 1_000_000
    end
  end
end
