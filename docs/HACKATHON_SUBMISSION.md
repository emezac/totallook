# YouCam API Hackathon submission checklist

This document maps TotalLook to the official submission requirements and makes
the project straightforward to reproduce.

## Category and value

**Category:** Skin AI + Apparel Virtual Try-On.

**Retail problem:** online shoppers must separately guess whether a colour
complements them and imagine how a selected garment will look. Retailers also
need governance, auditability and tenant isolation before adding these
capabilities to their own customer journeys.

**Product answer:** a retailer-owned capture and fitting-room experience backed
by a multi-tenant A2A gateway. Perfect Corp supplies measured facial colours,
skin analysis and the generated Clothes VTO image. TotalLook adds transparent
CIE Lab colour matching, catalogue policy, orchestration, traceability and
human escalation.

## Significant work completed during the submission period

The project was significantly extended after the hackathon submission period
opened:

- added the Aurora Atelier retailer-owned reference storefront;
- integrated the real Perfect Corp `cloth-v3` task, polling and error handling;
- added Perfect Corp File API upload for browser, localhost and private images;
- connected separate face and full-body capture inputs end to end;
- added a controlled four-tuxedo catalogue with CIE Lab/Delta E evidence;
- added explicit live-versus-simulated integration evidence to API responses;
- added tenant-scoped A2A discovery, quotas and independent clients;
- added traceability, suggestions and human-review escalation;
- added automatic 24-hour purge of stored shopper and generated image bytes;
- created project-owned synthetic demo inputs and removed third-party retailer
  names from the judged experience.

Git history and source changes provide the implementation record.

## Reproduction

```bash
cp .env.example .env
# set YOUCAM_API and keep YOUCAM_MODE=real for live judging
bundle install
bin/rails db:prepare db:seed
bin/dev
# Rails listens on http://localhost:5001 (port 5000 is used by AirPlay on macOS).
python3 demo/adk_web_demo/server.py
```

Open:

- `http://localhost:5001/demo/storefront` — shopper journey and live VTO lab;
- `http://localhost:5001/hub` — delivered recommendations and metrics;
- `http://localhost:5001/traceability` — run and decision evidence;
- `http://localhost:5001/architecture` — system boundaries and data flow;
- `http://localhost:8000` — independent retailer A2A client.

Run `bundle exec rspec` for the deterministic test suite. Tests force
`YOUCAM_MODE=fake` and never consume API units.

Immediately before recording, run:

```bash
bin/hackathon-check
```

This performs read-only readiness checks against the agent-card endpoint. It
does not create a YouCam task or consume API units.

## Evidence required in the final video

1. Show the storefront disclosure reading `LIVE API`.
2. Capture or select the project-owned face input.
3. Show measured facial-colour output and the CIE Lab garment match.
4. Select a tuxedo and show a real generated `cloth-v3` output.
5. Show result metadata naming `Perfect Corp YouCam API`, `cloth-v3`, and
   `live`.
6. Briefly show traceability and tenant isolation.
7. State that workflow confidence is a TotalLook heuristic, not a size or
   physical-fit guarantee.

The deterministic A2A replay may be used for a stable architecture scene, but
it must be labelled as a replay and must not replace the live YouCam evidence.

## Repository and judge access

Share the repository privately with `contact_event@PerfectCorp.com`, or publish
it with an appropriate project licence. Never commit `.env` or API keys.
Provide a free, working test URL or exact local instructions and credentials.
Keep the judged build available through the end of the judging period.

## Pre-submission safety checks

- all submission text, captions and instructions are in English;
- video duration is between one and three minutes;
- no third-party retailer names, logos, copyrighted music or unlicensed media;
- screenshots and video use the project-owned synthetic model or an image for
  which the entrant has explicit permission;
- YouTube/Vimeo video is public and shows the app functioning;
- repository instructions match the exact submitted build;
- secrets, real customer data and personally identifying shopper references
  are absent.
