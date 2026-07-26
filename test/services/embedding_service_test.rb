require "test_helper"

class EmbeddingServiceTest < ActiveSupport::TestCase
  test "calls Ollama when LLM_PROVIDER is unset" do
    stub = stub_request(:post, "http://localhost:11434/api/embeddings")
      .with(body: { model: ENV.fetch("OLLAMA_EMBEDDING_MODEL"), prompt: "hello" }.to_json)
      .to_return(status: 200, body: { embedding: [ 0.1, 0.2, 0.3 ] }.to_json)

    result = EmbeddingService.call("hello")

    assert_requested stub
    assert_equal [ 0.1, 0.2, 0.3 ], result
  end

  test "calls Gemini with 768 output dimensions and normalizes the result when LLM_PROVIDER is gemini" do
    with_env("LLM_PROVIDER" => "gemini", "GEMINI_API_KEY" => "test-key") do
      stub = stub_request(:post, "https://generativelanguage.googleapis.com/v1beta/models/gemini-embedding-001:embedContent")
        .with(
          headers: { "x-goog-api-key" => "test-key" },
          body: { content: { parts: [ { text: "hello" } ] }, outputDimensionality: 768 }.to_json
        )
        .to_return(status: 200, body: { embedding: { values: [ 3.0, 4.0 ] } }.to_json)

      result = EmbeddingService.call("hello")

      assert_requested stub
      assert_in_delta 1.0, Math.sqrt(result.sum { |x| x**2 }), 0.0001
      assert_equal [ 0.6, 0.8 ], result
    end
  end

  test "raises for an unknown provider" do
    with_env("LLM_PROVIDER" => "does-not-exist") do
      assert_raises(ArgumentError) { EmbeddingService.call("hello") }
    end
  end

  private
    def with_env(vars)
      original = vars.keys.to_h { |k| [ k, ENV[k] ] }
      vars.each { |k, v| ENV[k] = v }
      yield
    ensure
      original.each { |k, v| ENV[k] = v }
    end
end
