"""Tool functions for the TotalLook — Google ADK demo agent.

Each tool wraps a TotalLook A2A endpoint (or a curated demo preset) and returns
structured JSON that the ADK agent can present in the `adk web` UI.

TotalLook A2A surface (multi-tenant, authenticated with X-A2A-Key):
    POST /api/v1/a2a/agent_cards   → discover the account's agents
    POST /api/v1/a2a/invoke        → run the TotalLookCoordinator pipeline
                                     (SkinDiagnostic → InclusivityGuard →
                                      Qwen garment selection → YouCam VTO →
                                      Qwen rationale → maybe HITL escalation)
"""

import os
import re
import json

import httpx

TOTALLOOK_URL = os.getenv("TOTALLOOK_URL", "http://localhost:5001").rstrip("/")

# A browser-like UA — the Rails app gates some routes with `allow_browser :modern`.
_UA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 " \
      "(KHTML, like Gecko) Chrome/124.0 Safari/537.36 TotalLook-ADK/1.0"


# ─────────────────────────────────────────────────────────────────────────────
# Demo roster — the two seeded tenants (see db/seeds.rb)
# ─────────────────────────────────────────────────────────────────────────────
BRANDS = {
    "aurora": {
        "name": "Aurora Atelier",
        "slug": "aurora-atelier",
        "a2a_key": "key_aurora_demo_123",
        "consumer_ref": "client_mateo_101",
        "consumer_note": "Mateo — men's formalwear, adaptive needs = true, chest 100cm. Exercises the "
                         "InclusivityGuard adaptive filter.",
        "catalog": ["Obsidian Tuxedo", "Warm Ivory Dinner Jacket",
                    "Espresso Velvet Tuxedo", "Slate Blue Dinner Suit"],
        "collection": "mens_tuxedos",
        "hitl_expected": "sometimes (if VTO fit confidence < 0.8)",
    },
    "velvet": {
        "name": "Velvet & Co",
        "slug": "velvet-co",
        "a2a_key": "key_velvet_demo_456",
        "consumer_ref": "client_marcus_202",
        "consumer_note": "Marcus — men's luxury formalwear, slim fit, chest 102cm.",
        "catalog": ["Midnight Slate Dinner Suit", "Espresso Velvet Luxury Tuxedo"],
        "collection": "",
        "hitl_expected": "ALWAYS — 'outerwear_luxury' always "
                         "escalates to a human stylist review (status → pending_hitl).",
    },
}

# ─────────────────────────────────────────────────────────────────────────────
# Curated image presets.
#   * Selfies must be FRONTAL, well-lit, close-up faces or YouCam (real mode)
#     rejects them with error_face_position_too_small / error_face_angle_downward.
#   * In YOUCAM_MODE=fake the backend computes deterministic results from any URL,
#     so the demo always succeeds — recommended for live runs.
# ─────────────────────────────────────────────────────────────────────────────
SELFIE_PRESETS = {
    "man_frontal": f"{TOTALLOOK_URL}/demo-assets/aurora-demo-face.jpg",
}

BODY_PRESETS = {
    "full_body_studio": f"{TOTALLOOK_URL}/demo-assets/aurora-demo-body.png",
    "full_body_street": f"{TOTALLOOK_URL}/demo-assets/aurora-demo-body.png",
}


# ─────────────────────────────────────────────────────────────────────────────
# HTTP helpers
# ─────────────────────────────────────────────────────────────────────────────
def _headers(a2a_key: str) -> dict:
    return {
        "Content-Type": "application/json",
        "Accept": "application/json",
        "X-A2A-Key": a2a_key,
        "User-Agent": _UA,
    }


def _post(path: str, a2a_key: str, body: dict | None = None) -> tuple[int, dict]:
    url = f"{TOTALLOOK_URL}{path}"
    try:
        resp = httpx.post(url, headers=_headers(a2a_key), json=body or {}, timeout=180)
    except httpx.ConnectError:
        return 0, {"error": f"Cannot reach TotalLook at {url}. Is the Rails app running "
                            f"on {TOTALLOOK_URL}? (bin/rails server -p 5001)"}
    ctype = resp.headers.get("content-type", "")
    if "application/json" in ctype:
        try:
            return resp.status_code, resp.json()
        except Exception:
            return resp.status_code, {"raw": resp.text[:500]}
    # Non-JSON (usually a Rails 500 error page) — extract the useful bit.
    return resp.status_code, {"error": _extract_backend_error(resp.text)}


def _extract_backend_error(html: str) -> str:
    youcam = re.search(r"YouCam[^<\n]*failed: (error_[a-z_]+)", html)
    if youcam:
        reason = youcam.group(1)
        hint = ""
        if "face" in reason:
            hint = (" — the selfie is not a clean frontal close-up. Try another "
                    "selfie preset, OR set YOUCAM_MODE=fake in the Rails app's .env "
                    "for a guaranteed demo run (deterministic, no YouCam credits).")
        return f"YouCam skin analysis failed: {reason}{hint}"
    exc = re.search(r"<h1>\s*(.*?)\s*</h1>", html, re.DOTALL)
    if exc:
        return re.sub(r"\s+", " ", exc.group(1))[:300]
    return "Backend returned a non-JSON error (HTTP 500). Check the Rails logs."


# ─────────────────────────────────────────────────────────────────────────────
# Tools
# ─────────────────────────────────────────────────────────────────────────────
def check_backend_health() -> dict:
    """Check that the TotalLook Rails backend is reachable."""
    url = f"{TOTALLOOK_URL}/up"
    try:
        resp = httpx.get(url, headers={"User-Agent": _UA}, timeout=8)
    except httpx.ConnectError:
        return {"status": "unreachable", "backend_url": TOTALLOOK_URL,
                "hint": "Start it with `bin/rails server -p 5001`."}
    healthy = resp.status_code < 500
    return {
        "status": "healthy" if healthy else "unhealthy",
        "http_code": resp.status_code,
        "backend_url": TOTALLOOK_URL,
    }


def list_brands() -> dict:
    """List the seeded demo brands (multi-tenant), their A2A keys, demo consumers,
    catalogs, and whether invoking them is expected to trigger a HITL escalation."""
    return {"brands": BRANDS, "presets": {
        "selfies": list(SELFIE_PRESETS.keys()),
        "bodies": list(BODY_PRESETS.keys()),
    }}


def _resolve_key(brand_or_key: str) -> str:
    """A known brand alias ('aurora'/'velvet') → its seeded key; otherwise treat
    the value as a literal a2a_key (e.g. one returned by onboard_store)."""
    b = BRANDS.get(brand_or_key)
    return b["a2a_key"] if b else brand_or_key


def onboard_store(name: str) -> dict:
    """Self-service store onboarding via POST /api/v1/a2a/register (no key needed).

    This is how ANY new store joins the platform: it returns a fresh A2A key to
    use on every other call. Pass that key as `brand_or_key` to register_garment
    and tryon.

    Args:
        name: The store's display name, e.g. 'Aurora Boutique'.
    """
    code, data = _post("/api/v1/a2a/register", "", {"name": name})
    if code != 201:
        return {"http_code": code, **data}
    return {
        "account": data.get("account"),
        "a2a_key": data.get("a2a_key"),
        "note": "Use this a2a_key as brand_or_key in register_garment and tryon.",
    }


def register_garment(
    brand_or_key: str,
    sku: str,
    name: str = "",
    category: str = "apparel",
    image_url: str = "",
    primary_color_hex: str = "",
    adaptive_friendly: bool = False,
) -> dict:
    """Add (or update) a garment in a store's catalog via POST /api/v1/a2a/garments.

    Args:
        brand_or_key: 'aurora'/'velvet' or an a2a_key from onboard_store.
        sku: Unique SKU within the store, e.g. 'AUR-DRESS-01'.
        name: Human-readable garment name.
        category: e.g. 'dress', 'top', 'outerwear_luxury'.
        image_url: PUBLIC image URL of the garment (Perfect Corp requires public URLs).
        primary_color_hex: e.g. '#2E8B57'.
        adaptive_friendly: True if suitable for adaptive-needs shoppers.
    """
    body = {"sku": sku, "name": name, "category": category, "image_url": image_url,
            "primary_color_hex": primary_color_hex, "adaptive_friendly": adaptive_friendly}
    code, data = _post("/api/v1/a2a/garments", _resolve_key(brand_or_key), body)
    return {"http_code": code, **data}


def tryon(
    brand_or_key: str = "aurora",
    body_preset: str = "full_body_studio",
    garment_sku: str = "",
    garment_image_url: str = "",
    body_photo_url: str = "",
    consumer_ref: str = "",
    gender: str = "",
) -> dict:
    """Face-LESS virtual try-on via POST /api/v1/a2a/tryon — the store's main
    entry point. Needs only a garment (by catalog SKU or public image URL) and a
    body photo. No selfie / facial analysis required, so it never fails on face
    quality — ideal for retail at scale.

    Args:
        brand_or_key: 'aurora'/'velvet' or an a2a_key from onboard_store.
        body_preset: full_body_studio / full_body_street (used if body_photo_url blank).
        garment_sku: SKU from the store's catalog (preferred).
        garment_image_url: OR a public garment image URL (ad-hoc, no catalog needed).
        body_photo_url: Explicit body photo URL (overrides body_preset).
        consumer_ref: Optional shopper id.
    """
    body = body_photo_url or BODY_PRESETS.get(body_preset) or BODY_PRESETS["full_body_studio"]
    payload = {"body_photo_url": body}
    if garment_sku:
        payload["garment_sku"] = garment_sku
    if garment_image_url:
        payload["garment_image_url"] = garment_image_url
    if consumer_ref:
        payload["consumer_ref"] = consumer_ref
    if gender:
        payload["gender"] = gender

    code, data = _post("/api/v1/a2a/tryon", _resolve_key(brand_or_key), payload)
    if code != 200:
        return {"http_code": code, **data}
    return {
        "status": data.get("status"),
        "garment": data.get("garment"),
        "vto_image_url": data.get("vto_image_url"),
        "fit_confidence": data.get("fit_confidence"),
        "face_required": False,
    }


def discover_agents(brand: str = "aurora") -> dict:
    """Discover a brand's agents via the A2A protocol (POST /api/v1/a2a/agent_cards).

    Demonstrates multi-tenant discovery: each brand's X-A2A-Key returns only that
    account's agents and identity.

    Args:
        brand: 'aurora' (Aurora Atelier) or 'velvet' (Velvet & Co).
    """
    b = BRANDS.get(brand)
    if not b:
        return {"error": f"Unknown brand '{brand}'. Use 'aurora' or 'velvet'."}
    code, data = _post("/api/v1/a2a/agent_cards", b["a2a_key"])
    if code != 200:
        return {"brand": brand, "http_code": code, **data}
    return {
        "brand": brand,
        "protocol": f"{data.get('protocol')} v{data.get('version')}",
        "account": data.get("account"),
        "agents": data.get("agents", []),
    }


def style_consumer(
    brand: str = "aurora",
    consumer_ref: str = "",
    selfie_preset: str = "man_frontal",
    body_preset: str = "full_body_studio",
    selfie_url: str = "",
    body_photo_url: str = "",
) -> dict:
    """Run the full TotalLook styling pipeline for one consumer via
    POST /api/v1/a2a/invoke.

    This single call exercises the whole agentic chain inside TotalLook:
      1. SkinDiagnosticAgent  — YouCam facial color + skin analysis
      2. InclusivityGuardAgent — deterministic measurement/adaptive filtering
      3. Qwen (via agentkit)   — selects the best garment SKU
      4. StylingVTOAgent       — YouCam virtual try-on + fit confidence
      5. Qwen                  — natural-language rationale
      6. HITL escalation       — luxury outerwear or low fit confidence →
                                 status 'pending_hitl'

    Args:
        brand: 'aurora' or 'velvet' (selects the A2A key + default consumer).
        consumer_ref: Override the consumer external ref. Blank = brand default.
        selfie_preset: The project-owned man_frontal preset.
        body_preset: One of full_body_studio / full_body_street.
        selfie_url: Explicit selfie URL (overrides selfie_preset).
        body_photo_url: Explicit body photo URL (overrides body_preset).
    """
    b = BRANDS.get(brand)
    if not b:
        return {"error": f"Unknown brand '{brand}'. Use 'aurora' or 'velvet'."}

    ref = consumer_ref or b["consumer_ref"]
    selfie = selfie_url or SELFIE_PRESETS.get(selfie_preset) or SELFIE_PRESETS["man_frontal"]
    body = body_photo_url or BODY_PRESETS.get(body_preset) or BODY_PRESETS["full_body_studio"]

    payload = {
        "consumer_ref": ref,
        "selfie_url": selfie,
        "body_photo_url": body,
    }
    if b.get("collection"):
        payload["collection"] = b["collection"]
    code, data = _post("/api/v1/a2a/invoke", b["a2a_key"], payload)

    if code != 200:
        return {"brand": brand, "consumer_ref": ref, "http_code": code, **data}

    status = data.get("status")
    return {
        "brand": brand,
        "account": b["name"],
        "consumer_ref": ref,
        "status": status,
        "hitl_escalated": status == "pending_hitl",
        "garment": data.get("garment"),
        "vto_image_url": data.get("vto_image_url"),
        "rationale": data.get("rationale"),
        "inputs": {"selfie_url": selfie, "body_photo_url": body},
    }


def run_full_showcase() -> dict:
    """Run the complete end-to-end demo across BOTH tenants and return an
    aggregated result: health → discovery (both brands) → style Mateo @ Aurora →
    style Marcus @ Velvet (which always triggers a HITL stylist review)."""
    out = {"steps": []}

    out["steps"].append({"1_health": check_backend_health()})
    out["steps"].append({"2_discover_aurora": discover_agents("aurora")})
    out["steps"].append({"3_discover_velvet": discover_agents("velvet")})
    out["steps"].append({"4_style_mateo_aurora": style_consumer(
        brand="aurora", selfie_preset="man_frontal", body_preset="full_body_studio")})
    out["steps"].append({"5_style_marcus_velvet_hitl": style_consumer(
        brand="velvet", selfie_preset="man_frontal", body_preset="full_body_street")})

    # ── New-store journey: onboard → catalog → FACE-LESS try-on ──────────────
    onboarding = onboard_store("Aurora Boutique (demo)")
    out["steps"].append({"6_onboard_new_store": onboarding})
    new_key = onboarding.get("a2a_key")
    if new_key:
        out["steps"].append({"7_register_garment": register_garment(
            new_key, sku="TUX-DEMO-01", name="Obsidian Demo Tuxedo", category="cloth",
            image_url=f"{TOTALLOOK_URL}/tuxedos/obsidian-black.png",
            primary_color_hex="#111214", adaptive_friendly=True)})
        out["steps"].append({"8_faceless_tryon": tryon(
            new_key, garment_sku="TUX-DEMO-01", body_preset="full_body_studio",
            consumer_ref="aurora_shopper_1")})

    # Compact takeaways for the agent to narrate.
    velvet = out["steps"][4]["5_style_marcus_velvet_hitl"]
    out["summary"] = {
        "tenants_exercised": ["Aurora Atelier", "Velvet & Co"],
        "capabilities_shown": [
            "Self-service store onboarding (issues an A2A key)",
            "Store catalog registration",
            "Face-LESS virtual try-on (retail at scale, no selfie)",
            "A2A multi-tenant discovery (per-key agent cards)",
            "Skin diagnostics (YouCam facial color + skin analysis)",
            "Inclusive, measurement-based garment filtering",
            "Qwen-powered garment selection + rationale",
            "Virtual try-on with fit confidence",
            "Human-in-the-loop escalation on luxury outerwear",
        ],
        "hitl_triggered_for_velvet": velvet.get("hitl_escalated"),
        "new_store_faceless_tryon_ok": bool(new_key),
    }
    return out
