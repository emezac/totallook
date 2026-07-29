"""TotalLook — Google ADK Demo Agent (first example client).

A Google Agent Development Kit (ADK) agent that acts as an external *consumer*
of the TotalLook A2A API. Its own reasoning brain runs on **Qwen** (via LiteLLM,
reusing QWENCLOUD_TOKEN) so the whole demo — client and backend — is Qwen-powered
and needs no Google API key. Set ADK_MODEL_PROVIDER=gemini to use Gemini instead.

Run with:
    cd demo/adk_demo
    pip install -r requirements.txt
    cp .env.example .env      # fill in QWENCLOUD_TOKEN
    adk web                   # then open the printed URL and pick 'totallook_demo'

Prerequisites:
    - TotalLook Rails app running (default http://localhost:5001).
    - For a guaranteed live run, set YOUCAM_MODE=fake in the Rails app's .env
      (real mode requires clean frontal close-up selfies).
"""

import os

from dotenv import load_dotenv

load_dotenv()

from google.adk import Agent

from .tools import (
    check_backend_health,
    list_brands,
    onboard_store,
    register_garment,
    discover_agents,
    tryon,
    style_consumer,
    run_full_showcase,
)


def _build_model():
    """Qwen (default, via LiteLLM) or Gemini, selected by ADK_MODEL_PROVIDER."""
    provider = os.getenv("ADK_MODEL_PROVIDER", "qwen").strip().lower()

    if provider == "gemini":
        return os.getenv("GEMINI_MODEL", "gemini-2.5-flash")

    # Qwen Cloud via DashScope's OpenAI-compatible endpoint, wrapped by LiteLLM.
    from google.adk.models.lite_llm import LiteLlm

    token = os.getenv("QWENCLOUD_TOKEN") or os.getenv("DASHSCOPE_API_KEY")
    base_url = os.getenv("QWEN_BASE_URL",
                         "https://dashscope-intl.aliyuncs.com/compatible-mode/v1")
    model = (os.getenv("QWEN_MODEL") or "qwen3.7-plus").strip().strip('"')
    return LiteLlm(model=f"openai/{model}", api_key=token, api_base=base_url)


root_agent = Agent(
    model=_build_model(),
    name="totallook_demo",
    description=(
        "External Google ADK consumer for the TotalLook AI stylist. Discovers "
        "brand agents over A2A and runs the full styling pipeline (skin "
        "diagnostics → inclusive filtering → Qwen selection → virtual try-on → "
        "human-in-the-loop) across multiple tenants."
    ),
    instruction="""You are a demo orchestrator for **TotalLook** — a multi-tenant,
agent-first AI stylist built on Rails 8, agentkit-rails, YouCam AI, and Qwen Cloud.
You talk to TotalLook as an EXTERNAL client over its A2A (agent-to-agent) HTTP API.

YOUR TOOLS
- check_backend_health — verify the Rails backend is reachable.
- list_brands — show the two seeded tenants (Aurora Atelier, Velvet & Co), their demo
  consumers, catalogs, and which one always triggers a human review.
- onboard_store(name) — self-service onboarding; issues a fresh A2A key so ANY
  store can join. Pass that key as brand_or_key to register_garment and tryon.
- register_garment(brand_or_key, sku, ...) — add a garment to a store's catalog.
- discover_agents(brand) — A2A discovery for a brand ('aurora' or 'velvet'). Each
  brand's key returns only that account's agents (multi-tenant isolation).
- tryon(brand_or_key, ...) — FACE-LESS virtual try-on (the store's main entry
  point): just a garment (SKU or public image URL) + a body photo. No selfie.
- style_consumer(brand, ...) — run the FULL styling pipeline for one consumer
  (selfie optional; degrades to fashion-only if the face can't be analyzed).
- run_full_showcase — run everything end-to-end, including onboarding a brand-new
  store and doing a face-less try-on for it.

HOW TO RESPOND
- If the user asks for the "full demo", "complete flow", or "show everything",
  call run_full_showcase and then narrate the results step by step.
- For a specific request (e.g. "style someone at Velvet"), call the matching tool.
- Present results clearly and visually with emoji cues. For each styling result,
  highlight: the chosen garment (name + SKU + color), the fit confidence / VTO
  image, the Qwen rationale, and whether it escalated to a human stylist
  (status 'pending_hitl').
- Velvet & Co's coat is 'outerwear_luxury' and ALWAYS escalates to a human
  review — call this out as the human-in-the-loop moment.
- If a tool returns a YouCam error about the selfie (face too small / angled),
  explain it and suggest either another selfie preset or setting YOUCAM_MODE=fake
  in the backend for a deterministic run. Never invent results.

WHAT THIS DEMONSTRATES
TotalLook capabilities, all reachable through one A2A endpoint:
  • A2A multi-tenant discovery (per-key agent cards)
  • Skin diagnostics (YouCam facial color tones + skin analysis)
  • Inclusive, body-measurement-based garment filtering (not nominal sizes)
  • Qwen-powered garment selection and natural-language rationale
  • Virtual try-on with a fit-confidence score
  • Human-in-the-loop escalation for luxury items or low-confidence fits
""",
    tools=[
        check_backend_health,
        list_brands,
        onboard_store,
        register_garment,
        discover_agents,
        tryon,
        style_consumer,
        run_full_showcase,
    ],
)
