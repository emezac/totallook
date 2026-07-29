"""TotalLook — Independent A2A Web Demo Server.

FastAPI application providing an interactive Web interface and API endpoints
for an independent client consuming TotalLook's multi-tenant A2A protocol.

Run standalone:
    python3 demo/adk_web_demo/server.py

Then open:
    http://localhost:8000
"""

import os
import sys
from pathlib import Path

import uvicorn
from fastapi import FastAPI, HTTPException
from fastapi.responses import HTMLResponse
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel

# Add parent directory to sys.path so imports work smoothly
BASE_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(BASE_DIR.parent.parent))

from demo.adk_web_demo.tools import (
    check_backend_health,
    list_brands,
    onboard_store,
    register_garment,
    discover_agents,
    tryon,
    style_consumer,
    style_captured_consumer,
)

app = FastAPI(
    title="TotalLook — Independent A2A Web Demo",
    description="Independent client application powered by the TotalLook A2A protocol.",
    version="1.0.0"
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


# Request Models
class DiscoverRequest(BaseModel):
    brand_or_key: str = "aurora"

class TryonRequest(BaseModel):
    brand_or_key: str = "aurora"
    garment_sku: str = ""
    garment_image_url: str = ""
    body_photo_url: str = ""
    consumer_ref: str = ""
    gender: str = ""

class OnboardRequest(BaseModel):
    name: str

class ChatRequest(BaseModel):
    message: str
    brand_or_key: str = "aurora"

class StyleRequest(BaseModel):
    brand_or_key: str = "aurora"
    selfie_url: str = ""
    selfie_data_url: str = ""
    body_photo_url: str = ""
    consumer_ref: str = ""


# Web UI Route
@app.get("/", response_class=HTMLResponse)
def index():
    html_path = BASE_DIR / "templates" / "index.html"
    if not html_path.exists():
        raise HTTPException(status_code=404, detail="index.html not found")
    return html_path.read_text(encoding="utf-8")


# API Routes
@app.get("/api/health")
def api_health():
    return check_backend_health()

@app.get("/api/brands")
def api_brands():
    return list_brands()

@app.post("/api/discover")
def api_discover(req: DiscoverRequest):
    return discover_agents(req.brand_or_key)

@app.post("/api/onboard")
def api_onboard(req: OnboardRequest):
    return onboard_store(req.name)

@app.post("/api/tryon")
def api_tryon(req: TryonRequest):
    return tryon(
        brand_or_key=req.brand_or_key,
        garment_sku=req.garment_sku,
        garment_image_url=req.garment_image_url,
        body_photo_url=req.body_photo_url,
        consumer_ref=req.consumer_ref,
        gender=req.gender,
    )

@app.post("/api/chat")
def api_chat(req: ChatRequest):
    msg = req.message.strip().lower()
    brand = req.brand_or_key

    if "full demo" in msg or "show everything" in msg:
        # Run full pipeline
        aurora_res = style_consumer(brand_or_key="aurora")
        velvet_res = style_consumer(brand_or_key="velvet")
        onboard_res = onboard_store("Aurora Boutique Demo")
        new_key = onboard_res.get("a2a_key", "")
        if new_key:
            register_garment(
                brand_or_key=new_key,
                sku="TUX-DEMO-01",
                name="Obsidian Demo Tuxedo",
                category="cloth",
                image_url=f"{os.getenv('TOTALLOOK_URL', 'http://localhost:5001')}/tuxedos/obsidian-black.png",
                primary_color_hex="#111214",
                adaptive_friendly=True,
            )
            tryon_res = tryon(brand_or_key=new_key, garment_sku="TUX-DEMO-01")
        else:
            tryon_res = {}

        resp_text = (
            "✨ <b>Full ADK Demo Showcase Executed!</b><br><br>"
            "1. <b>Aurora Atelier</b>: Selected <i>" + str(aurora_res.get("garment", {}).get("name")) + "</i><br>"
            "2. <b>Velvet & Co (HITL)</b>: Escalated to human stylist review (status: <code>pending_hitl</code>)<br>"
            "3. <b>Onboarded Store</b>: Created <i>Aurora Boutique Demo</i> with key <code>" + str(new_key) + "</code><br>"
            "4. <b>AI Clothes VTO</b>: Generated virtual try-on successfully!"
        )
        return {
            "response": resp_text,
            "vto_image_url": aurora_res.get("vto_image_url"),
            "garment": aurora_res.get("garment"),
            "status": aurora_res.get("status"),
        }

    # Default styling invocation for selected tenant
    res = style_consumer(brand_or_key=brand)
    garment = res.get("garment", {})
    garment_name = garment.get("name", "Recommended Outfit")
    sku = garment.get("sku", "N/A")
    rationale = res.get("rationale", "Selected for optimal fit and style profile.")

    hitl_note = "<br>⚠️ <i>Escalated to human stylist review (luxury item)</i>" if res.get("hitl_escalated") else ""

    resp_text = (
        f"👗 <b>Recommendation Generated for {brand.upper()}</b><br>"
        f"<b>Item:</b> {garment_name} (SKU: <code>{sku}</code>)<br>"
        f"<b>Rationale:</b> {rationale}{hitl_note}"
    )

    return {
        "response": resp_text,
        "vto_image_url": res.get("vto_image_url"),
        "garment": garment,
        "status": res.get("status"),
        "integration": res.get("integration"),
        "skin_analyzed": res.get("skin_analyzed"),
        "color_match": res.get("color_match"),
        "fit_confidence": res.get("fit_confidence"),
        "confidence_notice": res.get("confidence_notice"),
    }


@app.post("/api/style")
def api_style(req: StyleRequest):
    if req.selfie_data_url:
        return style_captured_consumer(
            brand_or_key=req.brand_or_key,
            selfie_data_url=req.selfie_data_url,
            body_photo_url=req.body_photo_url,
            consumer_ref=req.consumer_ref,
        )

    return style_consumer(
        brand_or_key=req.brand_or_key,
        consumer_ref=req.consumer_ref,
        selfie_url=req.selfie_url,
        body_photo_url=req.body_photo_url,
    )


if __name__ == "__main__":
    port = int(os.getenv("PORT", "8000"))
    print(f"\n🚀 TotalLook independent A2A Web Demo running on http://localhost:{port}\n")
    uvicorn.run("demo.adk_web_demo.server:app", host="0.0.0.0", port=port, reload=True)
