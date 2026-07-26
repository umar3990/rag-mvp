require "test_helper"

class ChatCompletionServiceTest < ActiveSupport::TestCase
  test "calls Ollama when LLM_PROVIDER is unset" do
    stub = stub_request(:post, "http://localhost:11434/api/chat")
      .with(
        body: {
          model: ENV.fetch("OLLAMA_CHAT_MODEL"),
          messages: [ { role: "user", content: "hello" } ],
          stream: false
        }.to_json
      )
      .to_return(status: 200, body: { message: { content: "hi there" } }.to_json)

    result = ChatCompletionService.call("hello")

    assert_requested stub
    assert_equal "hi there", result
  end

  test "calls Gemini's generateContent when LLM_PROVIDER is gemini" do
    with_env("LLM_PROVIDER" => "gemini", "GEMINI_API_KEY" => "test-key") do
      stub = stub_request(:post, "https://generativelanguage.googleapis.com/v1beta/models/gemini-flash-latest:generateContent")
        .with(
          headers: { "x-goog-api-key" => "test-key" },
          body: { contents: [ { parts: [ { text: "hello" } ] } ] }.to_json
        )
        .to_return(
          status: 200,
          body: { candidates: [ { content: { parts: [ { text: "hi there" } ] } } ] }.to_json
        )

      result = ChatCompletionService.call("hello")

      assert_requested stub
      assert_equal "hi there", result
    end
  end

  test "raises for an unknown provider" do
    with_env("LLM_PROVIDER" => "does-not-exist") do
      assert_raises(ArgumentError) { ChatCompletionService.call("hello") }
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
