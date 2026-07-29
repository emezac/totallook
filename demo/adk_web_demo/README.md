# TotalLook — Google ADK Python Web Demo

An interactive, full-stack **Python Web application** for Google ADK and TotalLook's multi-tenant A2A (Agent-to-Agent) protocol.

Presents a modern glassmorphism web dashboard featuring:
- **AI Stylist Chat Interface** powered by Google ADK (Qwen/Gemini).
- **A2A Agent Explorer** showing remote agent cards discovered live over HTTP.
- **Retail Virtual Try-On Playground** for face-less VTO, with controlled men's
  tuxedo (`cloth-v3`) and Oxford footwear (`shoes`, explicit `gender: male`)
  presets.
- **Self-Service Store Onboarding** issuing live A2A API keys.

---

## Prerequisites

1. **TotalLook Rails Backend Running** (default `http://localhost:5001`):
   ```bash
   bin/rails server -p 5001
   ```

2. **Seeded Demo Data** (`bin/rails db:seed`):
   - Aurora Atelier (`key_aurora_demo_123`)
   - Velvet & Co (`key_velvet_demo_456`)

---

## Setup & Run

### Method 1: Standalone FastAPI Web Server (Recommended)

```bash
python3 demo/adk_web_demo/server.py
```
Open **`http://localhost:8000`** in your browser.

### Method 2: Official Google ADK Web CLI (`adk web`)

```bash
cd demo/adk_web_demo
adk web
```
Open the printed URL and pick `totallook_web_agent`.

---

## File Structure

- `server.py` — FastAPI web server serving the UI and API endpoints (`http://localhost:8000`).
- `templates/index.html` — Glassmorphism responsive Web UI with interactive tabs.
- `agent.py` — Google ADK `root_agent` definition (`adk web` compatible).
- `tools.py` — Python functions wrapping TotalLook's HTTP A2A protocol.
- `requirements.txt` — Python dependencies (`fastapi`, `uvicorn`, `google-adk`, `httpx`, `python-dotenv`, `litellm`).
