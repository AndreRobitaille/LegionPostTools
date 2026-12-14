require "test_helper"

class EndeavorHistoryProviderTest < ActiveSupport::TestCase
  test "Astra requests use stage reasoning strict structured output and no sampling parameters" do
    captured = []
    response = Struct.new(:status, :output_text, :model, :_request_id, :id, :usage).new(
      :completed, '{"valid":true,"issues":[]}', "gpt-6.3-astra", "request-test", "response-test",
      Struct.new(:input_tokens, :output_tokens, :total_tokens, :input_tokens_details, :output_tokens_details).new(10, 20, 30,
        Struct.new(:cached_tokens, :cache_write_tokens).new(4, 2), Struct.new(:reasoning_tokens).new(15)))
    client = Object.new
    client.define_singleton_method(:responses) { self }
    client.define_singleton_method(:create) { |**args| captured << args; response }
    provider = EndeavorHistory::Provider.new(client: client)
    result = provider.call(stage: "verify_discovery", input: { source: "Synthetic" }, schema: EndeavorHistory::Schemas.verification)
    request = captured.first
    assert_equal "gpt-6.3-astra", request[:model]
    assert_equal "medium", request.dig(:reasoning, :effort)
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
    assert_includes request[:instructions], "Check the candidate independently in both directions"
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
    assert_equal "gpt-6.3-astra", EndeavorHistory::Config.model("discovery")
    assert_equal "gpt-6.3-astra", EndeavorHistory::Config.model("verify_discovery")
    assert_equal "gpt-6-astra", EndeavorHistory::Config.model("shared_discovery")
    assert_equal "gpt-6.3-astra", EndeavorHistory::Config.model("verify_shared_discovery")
    assert_equal "high", EndeavorHistory::Config.reasoning("shared_discovery")
    assert_equal "medium", EndeavorHistory::Config.reasoning("verify_shared_discovery")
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

  test "Post 165 sends the evaluated Astra 6.3 prompts at medium effort for exactly three tasks" do
    deployment_env = YAML.safe_load_file(Rails.root.join("config/deploy.yml")).dig("env", "clear")
    settings = deployment_env.select { |name| name.start_with?("OPENAI_ENDEAVOR_") }
    previous = ENV.to_h.slice(*settings.keys)
    ENV.update(settings)

    assert_equal "gpt-6.2-sol", EndeavorHistory::Config.model("shared_discovery")
    assert_equal "high", EndeavorHistory::Config.reasoning("shared_discovery")
    # Hashes of the exact three instruction strings from the synthetic provider trials.
    hashes = {
      "discovery" => "b7924e0dd5d389da7c2d2ee124cd2da6050ea04dba03e848e2f1a6e1bc1e1a81",
      "verify_discovery" => "aaf1cb618285481a81188d6d7f5d049d3f2e95bdd645905d15a72b239a3771c3",
      "verify_shared_discovery" => "fd79dd1e4e086bb6256582f172c273eca4c6907c7e18d197401f1800436b9658"
    }
    hashes.each do |stage, digest|
      signature = EndeavorHistory::Config.stage_signature(stage)
      assert_equal [ "gpt-6.3-astra", "medium", digest ], signature.values_at("model", "reasoning", "instructions_sha256")
      assert_equal digest, Digest::SHA256.hexdigest(EndeavorHistory::Prompt.instructions(stage))
    end
    assert_equal hashes.keys.sort, EndeavorHistory::Config.signature["models"].select { |_, model| model == "gpt-6.3-astra" }.keys.sort
    assert_equal "gpt-6.1-sol", EndeavorHistory::Config.model("summary")
    assert_equal "gpt-6.2-sol", EndeavorHistory::Config.signature.dig("models", "shared_discovery")
  ensure
    settings&.each_key { |key| ENV[key] = previous[key] }
  end
end
