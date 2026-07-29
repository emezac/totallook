# TotalLook — Google ADK Demo Client

The **first example client** for TotalLook: a real [Google Agent Development
Kit (ADK)](https://google.github.io/adk-docs/) agent that consumes the TotalLook
A2A API as an external agent. A Ruby client will follow as a second example.

The ADK agent's own reasoning brain runs on **Qwen** (via LiteLLM, reusing your
`QWENCLOUD_TOKEN`), so the whole demo — client *and* backend — is Qwen-powered
and needs no Google API key.

```
┌─────────────────────┐   A2A / HTTP (X-A2A-Key)   ┌──────────────────────────┐
│  Google ADK agent   │ ─────────────────────────► │  TotalLook (Rails 8)     │
│  brain: Qwen (LiteLLM)                            │  agentkit + YouCam + Qwen │
└─────────────────────┘                            └──────────────────────────┘
```

## What it demonstrates

One A2A endpoint drives TotalLook's whole agentic pipeline:

| Capability | Where it shows up |
|---|---|
| **Self-service store onboarding** | `onboard_store(name)` → issues an A2A key (`POST /a2a/register`) |
| **Catalog registration** | `register_garment(key, sku, …)` (`POST /a2a/garments`) |
| **Face-LESS virtual try-on** | `tryon(key, garment_sku \| garment_image_url, …)` — no selfie needed (`POST /a2a/tryon`) |
| **A2A multi-tenant discovery** | `discover_agents('aurora' \| 'velvet')` — each brand key returns only its own agents |
| **Skin diagnostics** | YouCam facial color tones + skin analysis (`SkinDiagnosticAgent`) |
| **Inclusive filtering** | body-measurement / adaptive-needs filter, not nominal sizes (`InclusivityGuardAgent`) |
| **Qwen garment selection** | LLM picks the best SKU for the color profile |
| **Virtual try-on** | YouCam apparel VTO + fit-confidence score (`StylingVTOAgent`) |
| **Qwen rationale** | natural-language explanation of the pick |
| **Graceful degradation** | missing/bad selfie → `style_consumer` falls back to fashion-only (`skin_analyzed: false`) instead of failing |
| **Human-in-the-loop** | luxury outerwear or low fit confidence → `status: pending_hitl` |

## Prerequisites

1. **TotalLook Rails app running** (default `http://localhost:5001`):
   ```bash
   cd ../.. && bin/rails server -p 5001
   ```
   For a **guaranteed live run**, set `YOUCAM_MODE=fake` in the app's `.env`
   (deterministic results, no YouCam credits). In `real` mode YouCam needs a
   clean **frontal close-up** selfie or it rejects the image.

2. Seeded demo data (`bin/rails db:seed`) — provides the two brands below.

## Setup & run

```bash
cd demo/adk_demo
python3 -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env          # paste your QWENCLOUD_TOKEN
adk web                        # open the printed URL, pick "totallook_demo"
```

Then, in the ADK web chat, try:

- `run the full demo` → end-to-end, incl. onboarding a brand-new store + face-less try-on
- `onboard a store called Aurora Boutique, add a dress, and try it on` → the store journey
- `discover the agents for Velvet` → A2A discovery
- `style Sofia at Aurora` / `style someone at Velvet` (Velvet always triggers HITL)

## Demo tenants (from `db/seeds.rb`)

| Brand | A2A key | Consumer | Note |
|---|---|---|---|
| **Aurora Atelier** | `key_aurora_demo_123` | `client_mateo_101` | men's tuxedo collection + adaptive filter |
| **Velvet & Co** | `key_velvet_demo_456` | `client_marcus_202` | men's luxury formalwear → **always escalates to a human stylist** |

## Files

- `agent.py` — the ADK `root_agent` (model selection: Qwen via LiteLLM, or Gemini).
- `tools.py` — tool functions wrapping the TotalLook A2A API + curated presets.
- `.env.example` — configuration template.

## Switching the agent brain to Gemini (optional)

Set in `.env`:
```
ADK_MODEL_PROVIDER=gemini
GOOGLE_API_KEY=your-gemini-api-key
```
