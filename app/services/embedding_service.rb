require "net/http"
require "json"

# Provider chosen via LLM_PROVIDER (see docs/decisions/0007-gemini-for-production-embeddings-and-chat.md):
# Ollama locally ($0, no vendor), Gemini in production (free tier, no GPU/RAM
# needed on the hosting side). Both return a 768-dim vector so stored chunks
# stay comparable to each other regardless of which provider embedded them --
# see the ADR for what breaks if that stops being true.
class EmbeddingService
  class RequestFailed < StandardError; end

  EMBEDDING_DIMENSIONS = 768

  def self.call(text)
    case ENV.fetch("LLM_PROVIDER", "ollama")
    when "ollama" then call_ollama(text)
    when "gemini" then call_gemini(text)
    else raise ArgumentError, "Unknown LLM_PROVIDER: #{ENV['LLM_PROVIDER'].inspect}"
    end
  end

  # See ChatCompletionService::OLLAMA_READ_TIMEOUT -- same cold-start risk
  # (Ollama unloading an idle model) even though a warm embedding call
  # itself is fast (~0.1s).
  OLLAMA_READ_TIMEOUT = 180

  def self.call_ollama(text)
    uri = URI.join(ENV.fetch("OLLAMA_URL"), "/api/embeddings")
    request = Net::HTTP::Post.new(uri, "Content-Type" => "application/json")
    request.body = { model: ENV.fetch("OLLAMA_EMBEDDING_MODEL"), prompt: text }.to_json

    response = Net::HTTP.start(uri.hostname, uri.port, read_timeout: OLLAMA_READ_TIMEOUT) do |http|
      http.request(request)
    end

    raise RequestFailed, "Ollama returned #{response.code}: #{response.body}" unless response.is_a?(Net::HTTPSuccess)

    JSON.parse(response.body).fetch("embedding")
  end
  private_class_method :call_ollama

  def self.call_gemini(text)
    uri = URI("https://generativelanguage.googleapis.com/v1beta/models/gemini-embedding-001:embedContent")
    response = Net::HTTP.post(
      uri,
      {
        content: { parts: [ { text: text } ] },
        outputDimensionality: EMBEDDING_DIMENSIONS
      }.to_json,
      "Content-Type" => "application/json",
      "x-goog-api-key" => ENV.fetch("GEMINI_API_KEY")
    )

    raise RequestFailed, "Gemini returned #{response.code}: #{response.body}" unless response.is_a?(Net::HTTPSuccess)

    values = JSON.parse(response.body).dig("embedding", "values")
    # gemini-embedding-001 doesn't auto-normalize truncated output the way
    # gemini-embedding-2 does -- see the ADR for why this is normalized
    # anyway even though pgvector's cosine distance would be correct
    # without it.
    normalize(values)
  end
  private_class_method :call_gemini

  def self.normalize(vector)
    norm = Math.sqrt(vector.sum { |x| x * x })
    return vector if norm.zero?

    vector.map { |x| x / norm }
  end
  private_class_method :normalize
end
