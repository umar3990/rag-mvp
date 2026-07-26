# AI Customer Support Agent (RAG-powered)

A Rails 8 app that answers questions from your own documents — usable directly as a chat interface, or wired to a Gmail inbox as an automated support agent with a mandatory human-approval step before anything gets sent.

## What it does

**As a knowledge base / chat:** upload documents, ask questions in a Turbo-based chat UI, get answers with source citations pulled from your own content. Fully working end to end.

**As a support agent:** the same retrieval-and-answer pipeline, triggered by an inbound email instead of a chat box:

```
Gmail inbox
   │  n8n watches the inbox — thin relay only, no business logic
   ▼
POST /webhooks/gmail/:webhook_token        (idempotent — DB-constrained on Gmail's Message-Id)
   │  inbound Message written immediately — audit trail starts here, not at the end
   ▼
InboundEmailProcessingJob → ReplyGenerator
   │  retrieve relevant chunks (pgvector) → build prompt → Ollama chat completion
   ▼
Draft reply saved (review_status: pending) — nothing sends automatically, ever
   ▼
/reviews — human approves as-is, edits, or rejects
   │  on approve
   ▼
SendApprovedReplyJob → OutboundEmailService → n8n → Gmail
   (threaded via In-Reply-To/References; sent_at guards against double-send on retry)
```

Originally scoped as a standalone RAG chatbot; pivoted to this shape because it demonstrates automation integration, async job design, and human-in-the-loop patterns — what "AI engineering" roles actually screen for, beyond just calling an LLM API. Full reasoning in `docs/decisions/0003-pivot-to-customer-support-agent-pipeline.md`.

## Status

- [x] **Phase 1–2** — Infrastructure, auth, core models (`User`, `Organization`, `Document`)
- [x] **Phase 3** — RAG core: upload → chunk → embed → vector search → cited answer
- [x] **Phase 4** — Chat UI (Turbo), working end to end
- [x] **Phase 5 (Rails side)** — Webhook, idempotency, draft generation, approval UI, outbound send contract — all built and tested. What's *not* done is outside this codebase: a real n8n workflow and Google Cloud OAuth credentials for Gmail haven't been set up yet.
- [ ] **Phase 6** — Deploy (Kamal), architecture diagram, demo recording

## Stack

- Rails 8.1, PostgreSQL + pgvector (via the `neighbor` gem)
- Solid Queue for background jobs in production (Rails 8 built-in, no Redis/Sidekiq). Local dev currently runs the `:async` adapter instead — a native `pg` gem segfault under Solid Queue's concurrent connections on arm64 is tracked in `docs/decisions/0006-defer-solid-queue-locally-pg-segfault.md`, to be resolved before deploy.
- Ollama, running locally — `nomic-embed-text` for embeddings, `llama3.2:3b` for chat completion. Zero API cost, no external LLM vendor, no card on file.
- Hotwire (Turbo + Stimulus) — no separate frontend
- n8n as a thin Gmail relay (inbound trigger + outbound send); all decision logic stays in Rails, in git, testable
- Active Storage + `pdf-reader` for document ingestion
- Kamal for deploy (Rails 8 built-in)

## Setup

```bash
# Postgres (with pgvector) + n8n, via Docker
docker compose up -d

# Ollama runs natively on the host, not in Docker — install separately,
# then pull the two models used here:
ollama pull nomic-embed-text
ollama pull llama3.2:3b

# Ruby deps (Ruby 3.3.4, rvm gemset "rag-mvp")
bundle install

# create + migrate the database
bin/rails db:setup
```

Copy `.env.example` to `.env` and fill in real values — never commit `.env`.

```bash
bin/dev   # Rails server + Tailwind watcher
```

## Testing

24 test files across controllers, jobs, models, and services, plus VCR cassettes so tests replay real recorded Ollama responses instead of hitting the model on every run.

```bash
bundle exec rubocop
bin/rails test
```

CI is deliberately disabled for now — solo project, no second reviewer benefits from a GitHub Actions re-run of checks already run locally (`docs/decisions/0004-disable-ci-verify-locally.md`). Both commands above are run locally before every merge; `main` still requires a PR, just not a passing status check.

## Engineering notes

- `docs/decisions/` — numbered ADRs for every non-trivial decision (pgvector vs. a standalone vector DB, the pivot to a support-agent pipeline, the Solid Queue deferral, and others)
- `docs/webhook-contract.md` — full inbound/outbound contract between Rails and n8n: auth, payload shape, idempotency, response codes
- `notes.md` — running build log, including real bugs caught along the way (e.g. a nested-`<form>` HTML bug that every controller test passed but no browser ever would have)

## Built with AI pair-programming

Built session by session with Claude under a documented working agreement (`CLAUDE.md`): concepts explained before code gets written, non-trivial decisions recorded as ADRs, progress tracked across sessions. The goal was shipping this end to end *and* actually understanding every piece — not accepting generated code unreviewed.
