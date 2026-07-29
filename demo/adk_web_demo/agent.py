"""TotalLook — Google ADK Web Agent.

Defines the `root_agent` for Google ADK (`adk web` compatible).
Runs on Qwen (via LiteLLM) by default or Gemini.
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
)


def _build_model():
    provider = os.getenv("ADK_MODEL_PROVIDER", "qwen").strip().lower()

    if provider == "gemini":
        return os.getenv("GEMINI_MODEL", "gemini-2.5-flash")

    from google.adk.models.lite_llm import LiteLlm

    token = os.getenv("QWENCLOUD_TOKEN") or os.getenv("DASHSCOPE_API_KEY")
    base_url = os.getenv("QWEN_BASE_URL", "https://dashscope-intl.aliyuncs.com/compatible-mode/v1")
    model = (os.getenv("QWEN_MODEL") or "qwen3.7-plus").strip().strip('"')
    return LiteLlm(model=f"openai/{model}", api_key=token, api_base=base_url)


root_agent = Agent(
    model=_build_model(),
    name="totallook_web_agent",
    description=(
        "Web-enabled Google ADK consumer for the TotalLook AI Stylist platform. "
        "Discovers multi-tenant agent capabilities and runs try-ons and full styling pipelines."
    ),
    instruction="""You are the AI Stylist Assistant for **TotalLook** — an agentic fashion platform built on Rails 8, YouCam AI, and Qwen Cloud.
You interact with remote TotalLook brand agents over HTTP A2A protocol.

TOOLS AVAILABLE:
- check_backend_health: verifies Rails backend connection.
- list_brands: lists pre-seeded tenant brands (Aurora Atelier, Velvet & Co).
- onboard_store(name): self-service onboarding that issues a new A2A API key.
- register_garment(brand_or_key, sku, name, ...): registers a garment into a store's catalog.
- discover_agents(brand_or_key): discovers remote agent cards for a tenant.
- tryon(brand_or_key, garment_sku, ...): runs face-less virtual try-on.
- style_consumer(brand_or_key, consumer_ref, ...): runs full styling pipeline (skin diagnostics, inclusive filter, Qwen pick, VTO, rationale).

Respond clearly with structured results, highlight garment names, SKUs, VTO images, and HITL escalation status when applicable.
""",
    tools=[
        check_backend_health,
        list_brands,
        onboard_store,
        register_garment,
        discover_agents,
        tryon,
        style_consumer,
    ],
)
