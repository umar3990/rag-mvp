require "net/http"
require "json"

# Provider chosen via LLM_PROVIDER, same split as EmbeddingService -- see
# docs/decisions/0007-gemini-for-production-embeddings-and-chat.md.
# Single-shot: one prompt in, one reply out, no conversation history or
# tool-calling (see CLAUDE.md's "Deliberately deferred" -- the MVP's
# "AI Agent" step is one RAG call plus a confidence check, not an agentic
# loop).
class ChatCompletionService
  class RequestFailed < StandardError; end

  def self.call(prompt)
    case ENV.fetch("LLM_PROVIDER", "ollama")
    when "ollama" then call_ollama(prompt)
    when "gemini" then call_gemini(prompt)
    else raise ArgumentError, "Unknown LLM_PROVIDER: #{ENV['LLM_PROVIDER'].inspect}"
    end
  end

  # CPU inference for a RAG-augmented prompt (retrieved chunks + question)
  # reproducibly takes 40+ seconds on unaccelerated hardware -- comfortably
  # past Net::HTTP's 60s default read_timeout once the model isn't already
  # warm (Ollama unloads idle models after ~5 minutes). Set explicitly
  # rather than relying on the default.
  OLLAMA_READ_TIMEOUT = 180

  def self.call_ollama(prompt)
    uri = URI.join(ENV.fetch("OLLAMA_URL"), "/api/chat")
    request = Net::HTTP::Post.new(uri, "Content-Type" => "application/json")
    request.body = {
      model: ENV.fetch("OLLAMA_CHAT_MODEL"),
      messages: [ { role: "user", content: prompt } ],
      stream: false
    }.to_json

    response = Net::HTTP.start(uri.hostname, uri.port, read_timeout: OLLAMA_READ_TIMEOUT) do |http|
      http.request(request)
    end

    raise RequestFailed, "Ollama returned #{response.code}: #{response.body}" unless response.is_a?(Net::HTTPSuccess)

    JSON.parse(response.body).dig("message", "content")
  end
  private_class_method :call_ollama

  def self.call_gemini(prompt)
    # gemini-flash-latest, not a pinned version - Google has deprecated
    # pinned free-tier models out from under new API keys before (see
    # docs/decisions/0007-gemini-for-production-embeddings-and-chat.md).
    uri = URI("https://generativelanguage.googleapis.com/v1beta/models/gemini-flash-latest:generateContent")
    response = Net::HTTP.post(
      uri,
      { contents: [ { parts: [ { text: prompt } ] } ] }.to_json,
      "Content-Type" => "application/json",
      "x-goog-api-key" => ENV.fetch("GEMINI_API_KEY")
    )

    raise RequestFailed, "Gemini returned #{response.code}: #{response.body}" unless response.is_a?(Net::HTTPSuccess)

    JSON.parse(response.body).dig("candidates", 0, "content", "parts", 0, "text")
  end
  private_class_method :call_gemini
end
