require "test_helper"

class EndeavorHistoryProviderTest < ActiveSupport::TestCase
  test "Astra requests use stage reasoning strict structured output and no sampling parameters" do
    captured = []
    response = Struct.new(:status, :output_text, :model, :_request_id, :id, :usage).new(
      :completed, '{"valid":true,"issues":[]}', "gpt-6-astra", "request-test", "response-test",
      Struct.new(:input_tokens, :output_tokens, :total_tokens, :input_tokens_details, :output_tokens_details).new(10, 20, 30,
        Struct.new(:cached_tokens, :cache_write_tokens).new(4, 2), Struct.new(:reasoning_tokens).new(15)))
    client = Object.new
    client.define_singleton_method(:responses) { self }
    client.define_singleton_method(:create) { |**args| captured << args; response }
    provider = EndeavorHistory::Provider.new(client: client)
    result = provider.call(stage: "verify_discovery", input: { source: "Synthetic" }, schema: EndeavorHistory::Schemas.verification)
    request = captured.first
    assert_equal "gpt-6-astra", request[:model]
    assert_equal "high", request.dig(:reasoning, :effort)
    assert_equal true, request.dig(:text, :format, :strict)
    assert_equal false, request[:store]
    assert_equal :disabled, request[:truncation]
    assert_empty request[:tools]
    assert_equal :none, request[:tool_choice]
    assert_empty request.keys & %i[temperature top_p logprobs top_logprobs]
    assert_equal 30, result["total_tokens"]
    assert_equal 4, result["cached_input_tokens"]
    assert_equal 2, result["cache_write_tokens"]
    assert_equal 15, result["reasoning_tokens"]
    assert_equal "high", EndeavorHistory::Config.reasoning("summary")
    assert_includes request[:instructions], "Do not ask questions or request approval"
  end

  test "refused and incomplete responses never become a parsed result" do
    response = Struct.new(:status, :output_text).new(:incomplete, "{}")
    client = Object.new
    client.define_singleton_method(:responses) { self }
    client.define_singleton_method(:create) { |**_| response }
    error = assert_raises(EndeavorHistory::Error) { EndeavorHistory::Provider.new(client: client).call(stage: "summary", input: {}, schema: EndeavorHistory::Schemas.summary) }
    assert_equal "incomplete", error.category
  end

  test "Sol writes and checks summaries at high effort while Astra checks full source discovery" do
    previous = ENV["OPENAI_ENDEAVOR_MODEL"]
    ENV.delete("OPENAI_ENDEAVOR_MODEL")
    assert_equal "gpt-6-astra", EndeavorHistory::Config.model("discovery")
    assert_equal "gpt-6-astra", EndeavorHistory::Config.model("verify_discovery")
    assert_equal "gpt-6-astra", EndeavorHistory::Config.model("shared_discovery")
    assert_equal "gpt-6-astra", EndeavorHistory::Config.model("verify_shared_discovery")
    assert_equal "high", EndeavorHistory::Config.reasoning("shared_discovery")
    assert_equal "high", EndeavorHistory::Config.reasoning("verify_shared_discovery")
    assert_equal "gpt-6.1-sol", EndeavorHistory::Config.model("summary")
    assert_equal "gpt-6.1-sol", EndeavorHistory::Config.model("verify_summary")
    assert_equal "high", EndeavorHistory::Config.reasoning("summary")
    assert_equal "high", EndeavorHistory::Config.reasoning("verify_summary")
    ENV["OPENAI_ENDEAVOR_MODEL"] = "gpt-6.1-sol"
    assert_equal "gpt-6.1-sol", EndeavorHistory::Config.model("discovery")
    assert_equal "gpt-6.1-sol", EndeavorHistory::Config.signature["models"]["verify_discovery"]
    ENV["OPENAI_ENDEAVOR_MODEL"] = "gpt-6-astra"
    assert_equal "medium", EndeavorHistory::Config.reasoning("summary")
  ensure
    ENV["OPENAI_ENDEAVOR_MODEL"] = previous
  end

  test "shared discovery inherits stage overrides without changing summary settings" do
    keys = %w[OPENAI_ENDEAVOR_DISCOVERY_MODEL OPENAI_ENDEAVOR_VERIFY_DISCOVERY_MODEL OPENAI_ENDEAVOR_DISCOVERY_REASONING OPENAI_ENDEAVOR_VERIFY_DISCOVERY_REASONING]
    previous = ENV.to_h.slice(*keys)
    ENV["OPENAI_ENDEAVOR_DISCOVERY_MODEL"] = "synthetic-extractor"
    ENV["OPENAI_ENDEAVOR_VERIFY_DISCOVERY_MODEL"] = "synthetic-verifier"
    ENV["OPENAI_ENDEAVOR_DISCOVERY_REASONING"] = "medium"
    ENV["OPENAI_ENDEAVOR_VERIFY_DISCOVERY_REASONING"] = "high"
    assert_equal "synthetic-extractor", EndeavorHistory::Config.model("shared_discovery")
    assert_equal "synthetic-verifier", EndeavorHistory::Config.model("verify_shared_discovery")
    assert_equal "medium", EndeavorHistory::Config.reasoning("shared_discovery")
    assert_equal "high", EndeavorHistory::Config.reasoning("verify_shared_discovery")
  ensure
    keys.each { |key| ENV[key] = previous[key] }
  end

  test "Post 165 qualifies Sol for shared extraction and leaves full-source discovery on Astra" do
    deployment_env = YAML.safe_load_file(Rails.root.join("config/deploy.yml")).dig("env", "clear")
    settings = deployment_env.select { |name| name.start_with?("OPENAI_ENDEAVOR_") }
    previous = ENV.to_h.slice(*settings.keys)
    ENV.update(settings)

    assert_equal "gpt-6.2-sol", EndeavorHistory::Config.model("shared_discovery")
    assert_equal "high", EndeavorHistory::Config.reasoning("shared_discovery")
    assert_equal "gpt-6-astra", EndeavorHistory::Config.model("verify_shared_discovery")
    assert_equal "high", EndeavorHistory::Config.reasoning("verify_shared_discovery")
    assert_equal "gpt-6-astra", EndeavorHistory::Config.model("discovery")
    assert_equal "gpt-6.1-sol", EndeavorHistory::Config.model("summary")
    assert_equal "gpt-6.2-sol", EndeavorHistory::Config.signature.dig("models", "shared_discovery")
  ensure
    settings&.each_key { |key| ENV[key] = previous[key] }
  end
end
