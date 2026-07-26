# 7. Use Gemini API in production, keep Ollama for local dev

## Status
Accepted

## Context
Local development runs Ollama (`nomic-embed-text`, `llama3.2:3b`) natively
on the host - zero cost, no vendor, no card on file (see the "Local LLMs"
note in `CLAUDE.md`). Production is being deployed to free-tier hosting
(Render Web Service, 512MB-1GB RAM class), which has no GPU and not enough
RAM to run even a 3B-parameter model at usable latency. Something has to
run the embedding and chat completion calls in production instead.

## Decision
Production uses the Gemini API (`gemini-embedding-001` for embeddings,
`gemini-flash-latest` for chat completion) via an `LLM_PROVIDER`
environment variable (`ollama` in development, `gemini` in production)
read by `EmbeddingService` and `ChatCompletionService`. Local development
keeps using Ollama unchanged.

Chat completion uses the `-latest` alias, not a pinned version, on
purpose: a pinned `gemini-2.5-flash` returned a live 404 against this
project's own API key - "This model ... is no longer available to new
users" - despite being listed in the models API and referenced across
current documentation. Google has apparently deprecated specific pinned
free-tier models out from under new API keys before; `gemini-flash-latest`
tracks whatever Google currently points it at (confirmed resolving to
`gemini-3.6-flash` as of this writing) instead of pinning to a version
that can be pulled without notice.

Gemini's free tier is genuinely free (no card required, generous quota -
10M tokens/minute on embeddings) so this doesn't reintroduce the cost this
project was originally built to avoid; it trades "zero vendor" for "zero
cost, one vendor," which is the only option that fits the hosting
constraint.

## Dimension compatibility
`chunks.embedding` is a fixed `vector(768)` column, matching
`nomic-embed-text`'s output. `gemini-embedding-001` defaults to 3072
dimensions but supports an `output_dimensionality` parameter; requesting
768 keeps the column, the index, and every existing stored embedding
compatible - no migration needed, and chunks embedded by either provider
remain comparable to each other. Google's docs recommend manually
re-normalizing truncated `gemini-embedding-001` output; this is applied
even though pgvector's `<=>` cosine-distance operator normalizes by the
vectors' norms internally as part of its formula and would be correct
either way - matching the vendor's guidance is cheap and avoids surprises
if the distance metric ever changes.

## Consequences
- Whatever embeds a query has to match whatever embedded the stored
  chunks it's being compared against. `kb-mcp-server`'s production
  deployment must also switch to Gemini for its query embeddings (its own
  ADR covers this) - Ollama- and Gemini-embedded vectors are not
  comparable to each other even at the same dimensionality, since they
  come from different models.
- Two providers means two things that can fail differently. Development
  and production now exercise different code paths for the actual LLM
  calls, not just different endpoints - a bug specific to one provider's
  response shape won't necessarily show up locally.
- If Gemini's free tier is ever insufficient (rate limits hit in a demo),
  the same `LLM_PROVIDER` switch is the escape hatch to move to a paid
  tier or a different vendor without re-architecting.
