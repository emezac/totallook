"""Tool functions for TotalLook — Google ADK Python Web Demo.

Wraps TotalLook's multi-tenant A2A API (HTTP endpoints on Rails engine).
Default backend URL: http://localhost:5000
"""

import os
import re
import httpx

TOTALLOOK_URL = os.getenv("TOTALLOOK_URL", "http://localhost:5000").rstrip("/")
_UA = "Mozilla/5.0 TotalLook-ADK-WebDemo/1.0"

BRANDS = {
    "zara": {
        "name": "Zara Chic",
        "slug": "zara-chic",
        "a2a_key": "key_zara_demo_123",
        "consumer_ref": "client_sofia_101",
        "consumer_note": "Sofia — adaptive needs = true, bust 92cm. Exercises inclusive filter.",
        "catalog": ["Coral Summer Dress (adaptive)", "Warm Brown Leather Jacket"],
        "hitl_expected": "sometimes (if VTO fit confidence < 0.8)",
    },
    "velvet": {
        "name": "Velvet & Co",
        "slug": "velvet-co",
        "a2a_key": "key_velvet_demo_456",
        "consumer_ref": "client_elena_202",
        "consumer_note": "Elena — slim fit, bust 88cm.",
        "catalog": ["Midnight Blue Wool Coat (outerwear_luxury)"],
        "hitl_expected": "ALWAYS — luxury outerwear escalates to human stylist (status → pending_hitl).",
    },
}

SELFIE_PRESETS = {
    "woman_frontal": "https://images.unsplash.com/photo-1544005313-94ddf0286df2?w=1000&q=80",
    "man_frontal":   "https://images.unsplash.com/photo-1500648767791-00dcc994a43e?w=1000&q=80",
    "woman_warm":    "https://images.unsplash.com/photo-1531123897727-8f129e1688ce?w=1000&q=80",
}

BODY_PRESETS = {
    "full_body_studio": "https://images.unsplash.com/photo-1483985988355-763728e1935b?w=800&q=80",
    "full_body_street": "https://images.unsplash.com/photo-1487412720507-e7ab37603c6f?w=800&q=80",
}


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
        return 0, {"error": f"Cannot reach TotalLook backend at {url}. Is `bin/rails server -p 5000` running?"}
    
    ctype = resp.headers.get("content-type", "")
    if "application/json" in ctype:
        try:
            return resp.status_code, resp.json()
        except Exception:
            return resp.status_code, {"raw": resp.text[:500]}
    
    return resp.status_code, {"error": f"HTTP {resp.status_code}: {resp.text[:300]}"}


def _resolve_key(brand_or_key: str) -> str:
    b = BRANDS.get(brand_or_key)
    return b["a2a_key"] if b else brand_or_key


def check_backend_health() -> dict:
    """Check that the TotalLook Rails backend is reachable."""
    url = f"{TOTALLOOK_URL}/up"
    try:
        resp = httpx.get(url, headers={"User-Agent": _UA}, timeout=8)
        return {
            "status": "healthy" if resp.status_code == 200 else "degraded",
            "http_code": resp.status_code,
            "backend_url": TOTALLOOK_URL,
        }
    except Exception as e:
        return {
            "status": "unreachable",
            "error": str(e),
            "backend_url": TOTALLOOK_URL,
            "hint": "Start the Rails app with `bin/rails server -p 5000`."
        }


def list_brands() -> dict:
    """List seeded demo brands and available selfie/body presets."""
    return {
        "brands": BRANDS,
        "presets": {
            "selfies": SELFIE_PRESETS,
            "bodies": BODY_PRESETS,
        }
    }


def onboard_store(name: str) -> dict:
    """Self-service store onboarding via POST /api/v1/a2a/register."""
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
    category: str = "dress",
    image_url: str = "",
    primary_color_hex: str = "",
    adaptive_friendly: bool = False,
) -> dict:
    """Register a garment in catalog via POST /api/v1/a2a/garments."""
    body = {
        "sku": sku,
        "name": name,
        "category": category,
        "image_url": image_url,
        "primary_color_hex": primary_color_hex,
        "adaptive_friendly": adaptive_friendly,
    }
    code, data = _post("/api/v1/a2a/garments", _resolve_key(brand_or_key), body)
    return {"http_code": code, **data}


def discover_agents(brand_or_key: str = "zara") -> dict:
    """Discover a tenant's remote agent cards via POST /api/v1/a2a/agent_cards."""
    key = _resolve_key(brand_or_key)
    code, data = _post("/api/v1/a2a/agent_cards", key)
    if code != 200:
        return {"http_code": code, **data}
    return {
        "protocol": f"{data.get('protocol')} v{data.get('version')}",
        "account": data.get("account"),
        "agents": data.get("agents", []),
        "vto_categories": data.get("vto_categories", []),
        "quota": data.get("quota"),
    }


def tryon(
    brand_or_key: str = "zara",
    garment_sku: str = "",
    garment_image_url: str = "",
    body_photo_url: str = "",
    consumer_ref: str = "",
) -> dict:
    """Run face-less virtual try-on via POST /api/v1/a2a/tryon."""
    body = body_photo_url or BODY_PRESETS["full_body_studio"]
    payload = {"body_photo_url": body}
    if garment_sku:
        payload["garment_sku"] = garment_sku
    if garment_image_url:
        payload["garment_image_url"] = garment_image_url
    if consumer_ref:
        payload["consumer_ref"] = consumer_ref

    code, data = _post("/api/v1/a2a/tryon", _resolve_key(brand_or_key), payload)
    if code != 200:
        return {"http_code": code, **data}
    return {
        "status": data.get("status"),
        "garment": data.get("garment"),
        "vto_image_url": data.get("vto_image_url"),
        "fit_confidence": data.get("fit_confidence"),
        "vto_category": data.get("vto_category"),
    }


def style_consumer(
    brand_or_key: str = "zara",
    consumer_ref: str = "",
    selfie_url: str = "",
    body_photo_url: str = "",
) -> dict:
    """Run the full TotalLook styling pipeline via POST /api/v1/a2a/invoke."""
    b = BRANDS.get(brand_or_key)
    ref = consumer_ref or (b["consumer_ref"] if b else "shopper_101")
    selfie = selfie_url or SELFIE_PRESETS["woman_frontal"]
    body = body_photo_url or BODY_PRESETS["full_body_studio"]

    code, data = _post("/api/v1/a2a/invoke", _resolve_key(brand_or_key), {
        "consumer_ref": ref,
        "selfie_url": selfie,
        "body_photo_url": body,
    })

    if code != 200:
        return {"http_code": code, **data}

    return {
        "status": data.get("status"),
        "hitl_escalated": data.get("status") == "pending_hitl",
        "garment": data.get("garment"),
        "vto_image_url": data.get("vto_image_url"),
        "rationale": data.get("rationale"),
        "skin_analyzed": data.get("skin_analyzed", False),
    }
