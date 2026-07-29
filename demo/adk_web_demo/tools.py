"""Tool functions for the TotalLook independent A2A Web Demo.

Wraps TotalLook's multi-tenant A2A API (HTTP endpoints on Rails engine).
Default backend URL: http://localhost:5001
"""

import os
import re
import base64
import binascii
import json
import httpx

TOTALLOOK_URL = os.getenv("TOTALLOOK_URL", "http://localhost:5001").rstrip("/")
_UA = "Mozilla/5.0 TotalLook-ADK-WebDemo/1.0"

BRANDS = {
    "aurora": {
        "name": "Aurora Atelier",
        "slug": "aurora-atelier",
        "a2a_key": "key_aurora_demo_123",
        "consumer_ref": "client_mateo_101",
        "consumer_note": "Mateo — men's formalwear, adaptive needs = true, chest 100cm.",
        "catalog": [
            "Obsidian Peak-Lapel Tuxedo",
            "Warm Ivory Dinner Jacket",
            "Espresso Velvet Tuxedo",
            "Slate Blue Dinner Suit",
        ],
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
        "hitl_expected": "ALWAYS — luxury outerwear escalates to human stylist (status → pending_hitl).",
    },
}

SELFIE_PRESETS = {
    "demo_frontal": f"{TOTALLOOK_URL}/demo-assets/aurora-demo-face.jpg",
    "man_frontal":  f"{TOTALLOOK_URL}/demo-assets/aurora-demo-face.jpg",
}

BODY_PRESETS = {
    "full_body_studio": f"{TOTALLOOK_URL}/demo-assets/aurora-demo-body.png",
    "full_body_street": f"{TOTALLOOK_URL}/demo-assets/aurora-demo-body.png",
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
        return 0, {"error": f"Cannot reach TotalLook backend at {url}. Is `bin/rails server -p 5001` running?"}
    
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
        discovery_code, discovery = _post(
            "/api/v1/a2a/agent_cards", BRANDS["aurora"]["a2a_key"]
        )
        return {
            "status": "healthy" if resp.status_code == 200 else "degraded",
            "http_code": resp.status_code,
            "backend_url": TOTALLOOK_URL,
            "integration": discovery.get("integration") if discovery_code == 200 else None,
        }
    except Exception as e:
        return {
            "status": "unreachable",
            "error": str(e),
            "backend_url": TOTALLOOK_URL,
            "hint": "Start the Rails app with `bin/rails server -p 5001`."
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


def discover_agents(brand_or_key: str = "aurora") -> dict:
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
    brand_or_key: str = "aurora",
    garment_sku: str = "",
    garment_image_url: str = "",
    body_photo_url: str = "",
    consumer_ref: str = "",
    gender: str = "",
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
        "confidence_notice": data.get("confidence_notice"),
        "provider": data.get("provider"),
        "integration": data.get("integration"),
        "vto_category": data.get("vto_category"),
    }


def style_consumer(
    brand_or_key: str = "aurora",
    consumer_ref: str = "",
    selfie_url: str = "",
    body_photo_url: str = "",
) -> dict:
    """Run the full TotalLook styling pipeline via POST /api/v1/a2a/invoke."""
    b = BRANDS.get(brand_or_key)
    ref = consumer_ref or (b["consumer_ref"] if b else "shopper_101")
    selfie = selfie_url or SELFIE_PRESETS["man_frontal"]
    body = body_photo_url or BODY_PRESETS["full_body_studio"]
    collection = b.get("collection", "") if b else ""

    payload = {
        "consumer_ref": ref,
        "selfie_url": selfie,
        "body_photo_url": body,
    }
    if collection:
        payload["collection"] = collection

    code, data = _post("/api/v1/a2a/invoke", _resolve_key(brand_or_key), payload)

    if code != 200:
        return {"http_code": code, **data}

    return {
        "status": data.get("status"),
        "hitl_escalated": data.get("status") == "pending_hitl",
        "garment": data.get("garment"),
        "vto_image_url": data.get("vto_image_url"),
        "rationale": data.get("rationale"),
        "skin_analyzed": data.get("skin_analyzed", False),
        "color_match": data.get("color_match"),
        "fit_confidence": data.get("fit_confidence"),
        "integration": data.get("integration"),
        "confidence_notice": data.get("confidence_notice"),
    }


def style_captured_consumer(
    brand_or_key: str,
    selfie_data_url: str,
    body_photo_url: str = "",
    consumer_ref: str = "",
) -> dict:
    """Upload a browser capture, then invoke the same tenant-scoped pipeline."""
    key = _resolve_key(brand_or_key)
    brand = BRANDS.get(brand_or_key)
    ref = consumer_ref or f"adk_capture_{os.urandom(6).hex()}"
    body = body_photo_url or BODY_PRESETS["full_body_studio"]

    try:
        header, encoded = selfie_data_url.split(",", 1)
        content_type = header.split(";")[0].removeprefix("data:") or "image/jpeg"
        image_bytes = base64.b64decode(encoded, validate=True)
    except (ValueError, binascii.Error):
        return {"error": "The browser capture is not a valid image data URL."}

    attestation = {
        "sdk": "independent-a2a-browser",
        "passed": False,
        "checks": {"source": "browser_capture"},
    }
    try:
        capture_response = httpx.post(
            f"{TOTALLOOK_URL}/skin_captures",
            headers={"X-A2A-Key": key, "Accept": "application/json"},
            data={
                "source": "upload",
                "consumer_ref": ref,
                "attestation": json.dumps(attestation),
            },
            files={"image": ("a2a-capture.jpg", image_bytes, content_type)},
            timeout=60,
        )
        capture = capture_response.json()
    except Exception as exc:
        return {"error": f"Could not upload browser capture: {exc}"}

    if capture_response.status_code != 201:
        return {"http_code": capture_response.status_code, **capture}

    payload = {
        "consumer_ref": ref,
        "skin_capture_id": capture.get("id"),
        "body_photo_url": body,
    }
    collection = brand.get("collection", "") if brand else ""
    if collection:
        payload["collection"] = collection

    code, data = _post("/api/v1/a2a/invoke", key, payload)
    if code != 200:
        return {"http_code": code, **data}

    return {
        "status": data.get("status"),
        "hitl_escalated": data.get("status") == "pending_hitl",
        "garment": data.get("garment"),
        "vto_image_url": data.get("vto_image_url"),
        "rationale": data.get("rationale"),
        "skin_analyzed": data.get("skin_analyzed", False),
        "color_match": data.get("color_match"),
        "fit_confidence": data.get("fit_confidence"),
        "integration": data.get("integration"),
        "confidence_notice": data.get("confidence_notice"),
    }
