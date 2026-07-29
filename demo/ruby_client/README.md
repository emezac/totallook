# TotalLook — Ruby A2A Client

The **second example consumer** for TotalLook (after the Google ADK / Python
one). A dependency-free Ruby client — stdlib `net/http` only, no gems — that
drives the whole A2A surface as an external store would.

```
┌──────────────────────┐   A2A / HTTP (X-A2A-Key)   ┌──────────────────────────┐
│  Ruby client         │ ─────────────────────────► │  TotalLook (Rails 8)     │
│  net/http, no gems   │                            │  agentkit + YouCam + Qwen │
└──────────────────────┘                            └──────────────────────────┘
```

## Run

```bash
# backend running (YOUCAM_MODE=fake gives instant, deterministic try-ons)
ruby demo/ruby_client/demo.rb
```

Env:
- `TOTALLOOK_URL` — backend base URL (default `http://localhost:5001`)
- `A2A_KEY` — optional; the demo self-onboards to get its own key

## What the demo shows

1. **Health** — backend reachable
2. **Onboard** — `register` issues a fresh A2A key
3. **Catalogue** — registers a multi-category catalogue (dress, shoes, bag)
4. **Discovery** — agents, `vto_categories`, live quota
5. **Face-less try-on** — one call per category (routes to the right YouCam feature)
6. **Total Look** — the full pipeline, fashion-only (no selfie), with the Qwen rationale
7. **Quota** — per-store usage snapshot

## Using the client library

`total_look_client.rb` is reusable on its own:

```ruby
require_relative "total_look_client"

client = TotalLook::Client.new(base_url: "http://localhost:5001")
client.register(name: "Aurora Atelier")          # sets client.a2a_key
client.register_garment(sku: "AUR-DRS-01", category: "dress",
                        image_url: "https://…jpg", primary_color_hex: "#FF7F50")

res = client.tryon(garment_sku: "AUR-DRS-01",
                   body_photo_url: "https://…jpg")
res.ok?                # => true
res["vto_image_url"]   # => "https://…"
res["fit_confidence"]  # => 0.82

look = client.total_look(body_photo_url: "https://…jpg")  # selfie optional
```

Every method returns a `TotalLook::Response` (the JSON hash + `#status` / `#ok?`).
Transport failures raise `TotalLook::Error`; HTTP 4xx (e.g. 429 quota) come back
as a non-`ok?` response so callers can branch on `res.status`.

## Notes

- **Real vs fake YouCam:** in `YOUCAM_MODE=real` try-ons hit YouCam and take a few
  seconds; `cloth` is verified, accessory categories follow the same S2S contract.
  `YOUCAM_MODE=fake` renders instantly for demos.
- Face-less throughout: no selfie is required for try-on or (optionally) Total Look.
