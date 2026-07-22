# TotalLook Engine

> **AI fashion recommendation engine** — combines facial colour analysis, semantic reasoning and virtual try-on in a single B2B flow.

---

## What this application does

**TotalLook Engine** is a multi-tenant SaaS platform for fashion brands. It receives two photographs of a consumer (a selfie and a full-body shot), analyses their colour profile with AI, selects the garment from the brand's catalog that biologically flatters them most, and generates a hyper-realistic virtual try-on image. The whole result is packaged into a JSON response that any external system can consume over the **A2A (Agent-to-Agent)** protocol.

### Value proposition

Most online purchase decisions are a guess. TotalLook replaces the guess with a reason: it does not just show how a garment looks on the user (VTO), it explains biologically *why* that specific colour flatters them — which is what removes purchase friction and, with it, returns.

---

## System architecture

```
External retailer / agent
        │
        │  POST /api/v1/a2a/invoke
        │  Header: X-A2A-Key
        ▼
┌──────────────────────────────────────────────┐
│         TotalLookCoordinatorAgent            │
│                                              │
│  1. SkinDiagnosticAgent                      │
│     └─ YouCam: facial_color_tones            │
│     └─ YouCam: skin_analysis                 │
│     └─ Persists SkinProfile + memory         │
│                                              │
│  2. InclusivityGuardAgent (deterministic)    │
│     └─ Filters by measurements + adaptive    │
│                                              │
│  3. LLM via agentkit-rails (chat)            │
│     └─ recall! of semantic memories          │
│     └─ Selects the optimal SKU               │
│                                              │
│  4. StylingVTOAgent                          │
│     └─ YouCam: apparel_vto                   │
│     └─ Persists VTOResult + memory           │
│                                              │
│  5. LLM via agentkit-rails (chat)            │
│     └─ Generates a natural-language rationale│
│                                              │
│  6. HITL: escalate to a stylist (if needed)  │
└──────────────────────────────────────────────┘
        │
        ▼  JSON response
  { garment, vto_image_url, rationale, status }
```

A rendered, interactive version of this diagram lives at **`/architecture`** in the running app.

---

## Agents

### `TotalLookCoordinatorAgent`
Main orchestrator of the whole flow. Runs the four agents in sequence and persists the outcome as a `TotalLookRecommendation`.

**Automatic HITL escalation:** if the VTO returns `fit_confidence < 0.8`, or the garment is in the `outerwear_luxury` category, the agent creates a `stylist_review` suggestion and moves the recommendation to `pending_hitl` for human review.

### `SkinDiagnosticAgent`
- Calls **YouCam Facial Color Tones Analyzer** for measured skin, eye and hair colour, then derives undertone (`warm/cool/neutral`), seasonal palette and skin depth via `YouCam::ColorTheory`.
- Calls **YouCam Skin Analysis** for wrinkle, pore, texture and acne concerns.
- Persists a `SkinProfile` to the database.
- Memorises the profile in the agent's vector memory for future use.

### `InclusivityGuardAgent`
A **100% deterministic** filter (no LLM). It guarantees candidate garments:
- Are `adaptive_friendly: true` when the consumer has `adaptive_needs`.
- Fit the consumer's body by comparing their bust measurement against each garment's `size_chart`.

### `StylingVTOAgent`
- Calls **YouCam AI Clothes Virtual Try-On** with the consumer's body photo and the chosen garment's image.
- Receives a hyper-realistic try-on image and a `fit_confidence` score (0–1).
- Persists the `VTOResult` and memorises the try-on to enrich future recommendations.

---

## YouCam (Perfect Corp) integration

The application integrates three endpoints of the YouCam S2S API:

Server: `https://yce-api-01.makeupar.com`. Auth is a plain bearer token — `Authorization: Bearer <YOUCAM_API>`.

| Feature | Endpoint | Purpose |
|---|---|---|
| AI Facial Color Tones Analyzer | `POST /s2s/v2.0/task/skin-tone-analysis` | Measures skin, eye, hair, lip and eyebrow colour |
| AI Skin Analysis | `POST /s2s/v2.0/task/skin-analysis` | Scores wrinkle, pore, texture and acne |
| AI Clothes Virtual Try-On | `POST /s2s/v2.0/task/cloth-v3` | Apparel virtual try-on |

### From measured colour to a retail decision

The Facial Color Tones Analyzer returns **hex values**, not an undertone and not a seasonal palette — those are interpretations, and deriving them is our work. `YouCam::ColorTheory` does it with the colour science the cosmetics industry uses:

```
sRGB → linear RGB → CIE XYZ (D65) → CIE L*a*b*
  ITA° = atan((L* − 50) / b*)   → skin depth (very light … deep)
  h_ab = atan(b* / a*)          → warm vs cool undertone
```

Undertone and depth together select one of four seasonal palettes, which is what the garment-matching prompt and the whole UI consume. This is the step that turns an API response into a recommendation.

### Asynchronous handling
Every feature is asynchronous. Two of them also require the file to exist on Perfect Corp's storage first:

1. `POST /s2s/v2.0/file/<feature>` registers the file and returns a `file_id` plus a pre-signed `requests[0].url`.
2. The bytes must be `PUT` to that URL. **Skipping this upload is precisely what makes the AI endpoints answer `404`.**
3. `POST /s2s/v2.0/task/<feature>` with `src_file_id` returns a `task_id`.
4. `GET /s2s/v2.0/task/<feature>/<task_id>` is polled every 2 seconds, up to 30 attempts, until `task_status` is `success` or `error`.

AI Clothes additionally accepts public image URLs via `src_file_url` / `ref_file_url`, so garment try-on skips steps 1–2 entirely.

The client downloads the retailer-supplied image (following redirects, capped at 10 MB), detects its content type, and drives that whole handshake.

### Operating modes
| Variable | Value | Behaviour |
|---|---|---|
| `YOUCAM_MODE` | `real` | Calls the real Perfect Corp API |
| `YOUCAM_MODE` | `fake` (default) | Uses `FakeClient` with simulated data |

---

## LLM usage

The LLM is used at **exactly 2 points** in the flow:

| Call | Purpose | Model |
|---|---|---|
| `select_garment` | Picks the optimal SKU by combining colour analysis, semantic memories and the catalog | `:default` |
| `build_rationale` | Explains in two sentences why that garment flatters the consumer | `:fast` |

Both calls have a **deterministic fallback**: if the LLM fails, `select_garment` uses `candidates.first` and `build_rationale` composes a template using the real undertone and hex. The client always receives a look.

### Semantic memory (`StyleDreamingJob`)
A recurring job that reads the last 7 days of observations across all consumers and detects per-brand style patterns via the LLM. The result is stored in vector memory as a `pattern` with `confidence: 0.90`, and `TotalLookCoordinatorAgent` recalls it via `recall!` on every new recommendation.

---

## A2A API (Agent-to-Agent)

The app exposes an A2A protocol endpoint for B2B integration with other agents or storefronts.

### Authentication
```
Header: X-A2A-Key: <account_key>
```

### `POST /api/v1/a2a/agent_cards`
Returns the catalog of agents available to the account.

```json
{
  "protocol": "A2A",
  "version": "1.0",
  "account": { "name": "Zara Chic", "slug": "zara-chic" },
  "agents": [
    { "id": "skin_diagnostic", "name": "Skin Diagnostic Agent", "input": ["selfie_url"] },
    { "id": "styling_vto",     "name": "Styling VTO Agent",     "input": ["garment_sku", "body_photo_url"] },
    { "id": "total_look",      "name": "Total Look Coordinator","input": ["selfie_url", "body_photo_url"] }
  ]
}
```

### `POST /api/v1/a2a/invoke`
Runs the full recommendation flow.

**Request:**
```json
{
  "consumer_ref": "client_sofia_101",
  "selfie_url": "https://cdn.retailer.com/sofia_selfie.jpg",
  "body_photo_url": "https://cdn.retailer.com/sofia_body.jpg"
}
```

**Successful response:**
```json
{
  "status": "delivered",
  "garment": {
    "sku": "ZARA-DRS-01",
    "name": "Coral Summer Dress",
    "primary_color_hex": "#FF7F50",
    "image_url": "https://...",
    "price": null
  },
  "vto_image_url": "https://yce-cdn.perfectcorp.com/vto/result.jpg",
  "rationale": "The coral dress brings out the warm undertone in your skin and complements your Warm Autumn palette naturally and harmoniously."
}
```

Returns `422` when no garment passes the inclusivity filter.

**Possible statuses:**
| Status | Description |
|---|---|
| `delivered` | Recommendation delivered directly |
| `pending_hitl` | Waiting on human stylist review |
| `delivered_overridden` | Delivered after a manual stylist adjustment |
| `rejected` | Rejected by the stylist |

---

## Admin panel (web UI)

### Mission Control (`/`)
- Multi-tenant view with a brand selector.
- Metrics: catalog size, registered consumers, looks delivered, pending stylist reviews, average fit confidence.
- Latest looks with the VTO image, garment colour swatch, skin undertone and palette swatches, fit-confidence meter and the generated rationale.
- Human review queue (HITL) with approve/reject actions.
- Recent brand memories with their confidence.
- Eligible catalog with imagery and colour bars.

### Architecture (`/architecture`)
- Full SVG system diagram: primary path, support services, response loop and legend.
- The six pipeline stages explained.
- A2A contract with request/response examples and status table.
- Design decisions and the data model.

### Traceability (`/traceability`)
- Agent invocation log (last 50): status, tokens, USD cost, duration, model.
- Vector memories stored in pgvector (last 30) with tags and confidence.
- Generated looks with full relations (consumer, garment, skin profile, VTO).
- Human review queue with priority and payload.
- Global stats: total invocations, successes, failures, memories, pending HITL, cumulative tokens and cost.

---

## Data model

```
accounts
  ├── users
  ├── garments (catalog with size_chart and colour)
  ├── consumers (measurements + preferences + adaptive_needs)
  └── total_look_recommendations
        ├── skin_profile (YouCam colour analysis result)
        ├── garment (selected garment)
        └── vto_result (VTO image + fit_confidence)

agentkit_memories (pgvector — 1536-dim embeddings)
agentkit_agent_logs (LLM traceability: tokens, cost, duration)
agentkit_agent_suggestions (HITL queue)
agentkit_evolution_items / agentkit_code_generations (self-evolution)
```

---

## Tech stack

| Component | Technology |
|---|---|
| Framework | Ruby on Rails 8.1 |
| Database | PostgreSQL + `vector` extension (pgvector) |
| Vector ORM | `pgvector` + `neighbor` |
| Agent framework | `agentkit-rails 0.1.0` (vendored) |
| A2A protocol | `ruby-a2a 0.1.0` (vendored) |
| LLM client | `ruby_llm 1.15.0` (vendored) + `ruby-openai` |
| Multi-tenancy | `acts_as_tenant` |
| Background jobs | Sidekiq + `sidekiq-cron` |
| Queue/Cache/Cable | Solid Queue / Solid Cache / Solid Cable |
| Frontend | Hotwire (Turbo + Stimulus) + Propshaft |
| Fashion AI | Perfect Corp YouCam S2S API |
| Deployment | Kamal + Thruster |

---

## Environment variables

Copy `.env.example` to `.env` and fill in:

```bash
# YouCam API (Perfect Corp) — key from https://yce.makeupar.com/api-console/en/api-keys/
YOUCAM_MODE=real          # "real" or "fake" (default: fake)
YOUCAM_API=...            # Perfect Corp API key (sent as a bearer token)
YOUCAM_GARMENT_CATEGORY=full_body   # optional, defaults to full_body

# LLM (OpenAI or compatible)
OPENAI_API_KEY=sk-...
```

Without `OPENAI_API_KEY` the app still works: both LLM calls fall back to their deterministic paths, and every failed invocation is visible at `/traceability`.

---

## Installation and setup

```bash
# 1. Install dependencies
bundle install

# 2. Create the database
bin/rails db:create db:migrate

# 3. Load sample data
bin/rails db:seed
# → Creates demo accounts:
#   - Zara Chic   (X-A2A-Key: key_zara_demo_123)
#   - Velvet & Co (X-A2A-Key: key_velvet_demo_456)

# 4. Boot every service
bin/dev
# Starts: Rails (Puma) + Sidekiq + Solid Queue + CSS watcher
```

---

## Image requirements

The YouCam engines validate their inputs, and demo photos usually fail these before they fail anything else:

| Input | Requirement |
|---|---|
| Selfie (colour tones) | Forward-facing, single person, face wider than 60% of the frame |
| Selfie (skin analysis) | Same, but the face must not touch the frame edges |
| Body photo (try-on) | Standing, facing forward, person filling ~80% of the frame, shoulders visible |

Typical rejections are `error_face_position_too_small`, `error_face_not_forward_facing` and `error_src_face_out_of_bound`. They are surfaced verbatim in `/traceability`.

## Quick end-to-end test

```bash
curl -X POST http://localhost:3000/api/v1/a2a/invoke \
  -H "Content-Type: application/json" \
  -H "X-A2A-Key: key_zara_demo_123" \
  -d '{
    "consumer_ref": "client_sofia_101",
    "selfie_url": "https://images.unsplash.com/photo-1494790108377-be9c29b29330?w=800&h=800&fit=facearea&facepad=1.6",
    "body_photo_url": "https://plugins-media.makeupar.com/strapi/assets/clothes_03_cccd5d4803.jpeg"
  }'
```

---

## Tests

```bash
bundle exec rspec
```

The suite pins `YOUCAM_MODE=fake`, so it never touches the network or spends credits. `FakeClient` emits measured hex colours the way the real analyser does and runs them through the same `ColorTheory` interpretation, so both clients are covered by the same assertions.

---

## Notes

- `YOUCAM_MODE=fake` allows development and testing **without consuming credits** on the real API.
- `FakeClient` mirrors the real contract — it emits measured hex colours and interprets them with the same `ColorTheory` code as the live client, so fake mode exercises the real logic.
- Agents carry **deterministic fallbacks**: if the LLM fails, the flow never breaks.
- Vector memory persists across calls: the brand learns from every recommendation.
