# TotalLook Engine — Outstanding work

Everything here was found by reading the code and running it, not by inspection alone.
Each item states the evidence, why it matters for judging, the fix, and how to verify it.

Ordered by impact on the submission.

**Status legend:** 🔴 blocks a judging criterion · 🟠 weakens one · 🟡 hygiene · 🔵 future work

---

## 🔴 1. Every LLM call fails — the reasoning layer is never exercised

### Evidence

All agent invocations recorded in `agentkit_agent_logs` have `status: "failed"`. Visible at
`/traceability`:

```
TotalLookCoordinatorAgent  failed  Missing configuration for Anthropic: anthropic_api_key
TotalLookCoordinatorAgent  failed  Missing configuration for Gemini: gemini_api_key
```

### Root cause

`Agentkit::Configuration` defaults to Anthropic and Google models:

```ruby
@llm_default_model = "claude-sonnet-4-6"   # used by select_garment
@llm_fast_model    = "gemini-2.5-flash"    # used by build_rationale
```

`Agentkit::ApplicationAgent#chat` calls `RubyLLM.chat(model: model_str)`, and `RubyLLM`
reads its credentials from its own configuration object
(`config.anthropic_api_key`, `config.gemini_api_key`, `config.openai_api_key`).

**Nothing in this application ever calls `RubyLLM.configure`.** `config/initializers/agentkit.rb`
sets domain options only. So the provider has no key, raises, and
`TotalLookCoordinatorAgent` silently falls back on both calls.

### Why it matters

The README sells "semantic reasoning" and the architecture page marks two LLM stages.
Right now `select_garment` always returns `candidates.first` and `build_rationale` always
returns the template string. A judge who opens `/traceability` sees a wall of red and
concludes the reasoning is decorative. This weakens **Technological Implementation** and
undercuts the core claim behind **Quality of the Idea**.

The deterministic fallbacks are a genuine strength — but only once the primary path is
shown working at least once. Right now they are indistinguishable from "the AI was never
wired up".

### Fix

Add `config/initializers/ruby_llm.rb`:

```ruby
RubyLLM.configure do |config|
  config.anthropic_api_key = ENV["ANTHROPIC_API_KEY"]
  config.gemini_api_key    = ENV["GEMINI_API_KEY"]
  config.openai_api_key    = ENV["OPENAI_API_KEY"]
end
```

Then supply a key for whichever provider you have. If you only hold an OpenAI key, also
repoint the models in `config/initializers/agentkit.rb`:

```ruby
config.llm_default_model = "gpt-4o"
config.llm_fast_model    = "gpt-4o-mini"
```

Note that `embedding_model` defaults to `gemini-embedding-2`, so vector memory writes need
a Google key unless that is repointed too. Check whether the 1536-dimension column in
`agentkit_memories` matches the embedding model you choose — a mismatch will fail on insert.

### Verify

```bash
bin/rails runner 'a = ApplicationAgent.new(user: User.first, account: Account.first); puts a.chat("Reply with OK", model: :fast)'
```

Then run a full A2A invoke and confirm `/traceability` shows `completed` rows with non-zero
tokens and cost. The cumulative token/cost line on that page only renders when real usage
exists — it is currently hidden.

**Effort:** ~15 minutes plus a key.

---

## 🔴 2. `db:seed` is blocked by a migration name collision

### Evidence

```
$ bin/rails db:seed
Multiple migrations have the name CreateAgentkitMemories.
Tasks: TOP => db:abort_if_pending_migrations
```

### Root cause

The same migration exists twice on the load path:

- `db/migrate/001_create_agentkit_memories.rb` (this app)
- `vendor/gems/agentkit-rails-0.1.0/db/migrate/001_create_agentkit_memories.rb` (the engine)

Rails appends engine migration paths, sees two classes with the same name, and aborts.

### Why it matters

Setup instructions in the README are `db:create db:migrate db:seed`. A judge following
them hits this on the first run. Nothing else about the project gets evaluated if it does
not boot.

### Fix

Pick one owner for those tables. Either:

- **Delete the app copies** (`db/migrate/001`–`005`) and install the engine's migrations
  properly via `bin/rails agentkit:install:migrations`, which renames them with a timestamp
  and an engine scope; or
- **Keep the app copies** and stop the engine contributing migrations, by removing
  `db/migrate` from its `Engine` config or vendoring the gem without that directory.

The first is the conventional Rails answer.

### Verify

```bash
bin/rails db:migrate:status   # no duplicate names
bin/rails db:seed             # completes without aborting
```

**Workaround until then:** `bin/rails runner 'load Rails.root.join("db/seeds.rb")'`, which
skips the pending-migration check.

**Effort:** ~30 minutes, needs care not to drop the existing schema.

---

## 🔴 3. There is no `.env.example`, though the README says to copy it

### Evidence

`ls -a` shows `.env` but no `.env.example`. The README instructs: *"Copy `.env.example` to
`.env` and fill in"*.

### Why it matters

Same as above: it is a first-five-minutes failure for anyone cloning the repo. It also
means the required variable set is undocumented anywhere executable.

### Fix

Commit `.env.example` (and confirm `.gitignore` still excludes `.env`):

```bash
# YouCam API (Perfect Corp) — https://yce.makeupar.com/api-console/en/api-keys/
YOUCAM_MODE=fake                    # "real" or "fake"
YOUCAM_API=
YOUCAM_GARMENT_CATEGORY=full_body   # optional
YOUCAM_BASE_URL=                    # optional override

# LLM provider — at least one is required for the reasoning stages
ANTHROPIC_API_KEY=
GEMINI_API_KEY=
OPENAI_API_KEY=
```

`YOUCAM_SECRET_KEY` should **not** be listed — see item 4.

**Effort:** 5 minutes.

---

## 🟡 4. `YOUCAM_SECRET_KEY` is dead configuration

### Evidence

After the client rewrite, `grep -rn "secret_key" app/` returns nothing. The variable is
still present in `.env`.

### Background

The old client read it into `@secret_key` and never used it. My earlier diagnosis — that a
missing signature handshake was causing the 404s — **was wrong**. The Perfect Corp docs are
explicit that authentication is a plain bearer token with the API key. The 404s came from
the wrong host, the wrong API version, wrong endpoint names, and the missing File API
upload step. All four are now fixed.

### Fix

Delete `YOUCAM_SECRET_KEY` from `.env`, from the README (already done), and from any
deployment secrets (`.kamal/`, CI). Leaving an unused credential in circulation is a small
but real security liability.

**Effort:** 5 minutes.

---

## 🟠 5. Impact is asserted, not demonstrated

### Evidence

The database holds 2 recommendations, 1 consumer with real measurements, and 3 garments.
The stylist queue has never contained an item, so `pending_hitl`, the priority badges and
the approve/reject actions have never been seen working.

### Why it matters

**Potential Impact** asks for a credible, specific case *based on what is demonstrated*.
The thesis is strong — colour-driven returns are a real cost in fashion e-commerce — but a
judge sees one look and no numbers.

### Fix

Seed a demo run that exercises the range the product claims to handle:

1. **Four to six consumers** with genuinely different measured undertones. Use portraits
   that pass validation (see item 8) across the ITA range, so `ColorTheory` produces warm,
   cool and neutral results rather than one repeated value.
2. **One consumer with `adaptive_needs: true`** whose measurements exclude most of the
   catalog, so `InclusivityGuardAgent` visibly does work — and ideally one that triggers
   `NoEligibleGarmentsError` and the 422 path.
3. **One recommendation that escalates**: either a `outerwear_luxury` garment (Velvet & Co's
   `VLT-FORMAL-01` already qualifies) or a low workflow confidence, so the stylist's desk is
   populated during the demo and approve/reject can be shown end to end.
4. **A cost figure.** Once item 1 is fixed, `/traceability` sums tokens and USD. "A complete
   look costs $X in inference and Y YouCam units" is the single most persuasive number you
   can put in front of a judge, and the plumbing already exists.

Consider writing this as `db/seeds/demo.rb` invoked explicitly, so it stays separate from
the idempotent baseline seeds.

**Effort:** 1–2 hours, mostly curating input photos.

---

## 🟠 6. `fit_confidence` is our heuristic, not a YouCam measurement

### Evidence

`YouCam::RealClient#fit_confidence` derives the score:

```ruby
return 0.55 if data["error"].present?
warnings = Array(data["warnings"]).size
[0.95 - (warnings * 0.15), 0.4].max.round(2)
```

The AI Clothes engine returns `results.url` and `task_status`. It does not return a fit
score.

### Why it matters

`fit_confidence` drives the HITL escalation threshold (`< 0.8`), appears as a large number
on the dashboard, and is stored as memory confidence. As implemented it is nearly always
`0.95`, so **the escalation branch effectively never fires from real data**. If a judge asks
"where does 95 come from?" the honest answer must be ready.

### Options

- **Be explicit.** Relabel it in the UI ("delivery confidence") and say in the README that it
  is derived from engine warnings, not a garment-fit measurement. Cheapest and honest.
- **Make it mean something.** Compute a real fit signal from data you already hold: the
  distance between the consumer's bust measurement and the midpoint of the matched
  `size_chart` band. That is a genuine fit confidence, it is deterministic, and it makes the
  0.8 threshold meaningful.
- **Combine both:** engine health × measurement fit.

The second option is recommended — it closes the loop with `InclusivityGuardAgent` and gives
the HITL threshold a defensible basis.

**Effort:** ~1 hour.

---

## 🟠 7. `InclusivityGuardAgent` checks one measurement and fails open

### Evidence

```ruby
def self.fits_measurements?(garment, consumer)
  chart = garment.size_chart
  m     = consumer.body_measurements
  return true if chart.blank? || m.blank?

  chart.values.any? { |range| m["bust"].to_f.between?(range["bust_min"].to_f, range["bust_max"].to_f) }
end
```

Only `bust` is considered. `waist` is stored on every consumer and never read. A garment
with no `size_chart` passes for everyone, and a consumer with no measurements matches
everything.

### Why it matters

This agent is the project's inclusivity claim and its most differentiated idea — the
architecture page labels it `NO LLM` precisely because eligibility must be deterministic.
A one-dimensional check that fails open is weaker than the story told about it.

### Fix

- Compare every measurement present in both the consumer record and the size chart, not just
  bust. Treat a missing measurement on either side as "unknown", and decide deliberately
  whether unknown means include or exclude — then document it.
- Consider failing **closed** for garments with no size chart, or surfacing them separately
  as "unsized" rather than silently treating them as universal fits.
- Add specs for the boundary cases: exact band edges, missing chart, missing measurements,
  adaptive consumer against a non-adaptive catalog.

**Effort:** ~1 hour including specs.

---

## 🟠 8. Input images fail YouCam validation more often than they succeed

### Evidence

Measured against the live API:

| Image | Result |
|---|---|
| `photo-1534528741775` at `w=400` | `error_face_position_too_small` |
| Same, `fit=crop&crop=faces&facepad=1.0` | `error_face_position_too_small` |
| `photo-1544005313` tight crop | `error_face_not_forward_facing` |
| `photo-1494790108377` at `fit=facearea&facepad=1.15` | success (colour tones) |
| Same at `facepad=1.15` | `error_src_face_out_of_bound` (skin analysis) |
| Same at `facepad=1.6` | success (skin analysis) |

Note the two skin endpoints want *different* framing: colour tones wants the face large,
skin analysis wants the face large **but not touching the edges**.

### Why it matters

A live demo that returns an error code instead of a look is the worst possible outcome in
front of judges. The documented requirements are strict: face wider than 60% of the frame,
forward-facing, single person; for try-on, standing, forward-facing, subject filling ~80%
of the frame with shoulders visible.

### Fix

- **Pin known-good demo assets.** Do not rely on live Unsplash transforms during a demo;
  host the validated images yourself. Working URLs are in the README.
- **Preflight and surface errors well.** The engine's error codes are precise and
  user-actionable (`error_face_angle_leftward`, "slightly rotate head right"). Map them to
  human guidance in the API response instead of letting them surface as a 500. Right now an
  engine rejection raises `YouCam::ApiError` out of `A2AController#invoke`, which is an
  unhandled 500 for the retailer — only `NoEligibleGarmentsError` is rescued.
- Consider the **JS Camera Kit** (`plugins-media.makeupar.com/v2.5-camera-kit/sdk.js`) for
  any consumer-facing capture: it validates pose, lighting and framing before upload, which
  is exactly the class of error above.

**Effort:** 30 minutes for the rescue and error mapping; more for the Camera Kit.

---

## 🟡 9. Skin analysis results are fetched but never read

### Evidence

`skin-analysis` v2.0 returns a signed **ZIP archive** URL, not inline scores:

```json
{ "results": { "url": "https://…/b4b8f106….zip" }, "task_status": "success" }
```

`RealClient#skin_analysis` stores `archive_url` and returns empty `scores` / `concerns`.
The dashboard therefore always shows "skin concerns: none".

### Why it matters

The project pays for a YouCam unit on every recommendation and uses none of the result. That
is both a cost and a missed opportunity: skin concerns are a natural bridge to product
recommendations beyond apparel.

### Options

- **Cheapest:** drop the `skin_analysis` call entirely until the data is used. Saves a unit
  and a round trip per recommendation, and removes a misleading empty field.
- **Better:** check whether `ai_skin_analysis` **v2.1** returns scores inline — the docs list
  a v2.1 reference, and the "Interpret Results" section shows an `output[]` array with
  `ui_score` / `raw_score` / `mask_urls` that the v2.0 response does not contain. The client
  already handles that shape, so switching versions may be a one-line change.
- **Fullest:** download and unzip the archive (needs `rubyzip`), and render the concern masks
  in the UI. Only worth it if the masks are actually shown.

Recommendation: try v2.1 first — it may be free.

**Effort:** 20 minutes to test v2.1; half a day for the archive path.

---

## 🟡 10. The web UI has no authentication

### Evidence

`ApplicationController` has no `before_action`. `DashboardController` and
`TraceabilityController` are open. `/traceability` exposes prompt previews, token costs,
vector memories and the HITL queue **across all tenants**, and the dashboard prints each
account's `a2a_key` in plain text.

`StylistReviewsController` additionally calls `skip_before_action :verify_authenticity_token`,
so approve/reject are unauthenticated state-changing POSTs.

### Why it matters

Acceptable for a hackathon demo, not something to leave unmentioned. `User` already has
`has_secure_password`, so the pieces exist. It also interacts with **Design**: a judge who
notices that the admin panel is world-open may read the product as less complete than it is.

### Fix

Minimum viable: a session controller, a `before_action :require_user` in
`ApplicationController`, and scoping the traceability queries to `current_user.account`. Drop
the CSRF skip once there is a real form.

If you deliberately leave it open for the demo, say so in the README so it reads as a choice
rather than an oversight.

**Effort:** 2–3 hours for real auth; 10 minutes to document the decision.

---

## 🟡 11. Bot users are created with hardcoded passwords

### Evidence

`Api::V1::A2AController#invoke`:

```ruby
User.create!(email: "bot@#{current_account.slug}.local", password: "a2a-secret-pass!", account: current_account)
```

`StyleDreamingJob#consolidate_for`:

```ruby
User.create!(email: "dreamer@#{account.slug}.local", password: "dreamer-pass-s3cure!", account: account)
```

### Why it matters

Two known credentials that grant account access, committed to the repository. Harmless while
there is no login (item 10); a real hole the moment there is one.

### Fix

Use `SecureRandom.hex(32)` for the generated password, or better, add a `system: true` flag
to `User` and skip password auth for those records entirely. Creating a user as a side effect
of an API request is itself worth revisiting — a per-account service user created in the
seeds would be cleaner.

**Effort:** 20 minutes.

---

## 🟡 12. Generated demo records are still in Spanish

### Evidence

```
skin_profiles.seasonal_palette → "Otoño Cálido", "Primavera Clara", "Invierno Frío"
agentkit_memories.content      → "Consumer 1 probó Vestido de Verano Coral…"
total_look_recommendations.rationale → Spanish template output
```

The application now operates entirely in English; these rows predate the change. Seeds were
made idempotent and authoritative, so garment names were corrected, but generated records
were left alone deliberately — deleting them is destructive and was your call to make.

### Fix

```bash
bin/rails runner 'TotalLookRecommendation.delete_all; VTOResult.delete_all; SkinProfile.delete_all; Agentkit::Memory.delete_all; Agentkit::AgentLog.delete_all'
```

Then regenerate with the demo run from item 5. Note that `ApplicationHelper::PALETTE_HEX`
intentionally retains the Spanish palette keys so old records still resolve to a swatch;
once the data is purged, those entries can be removed.

**Effort:** 5 minutes, best combined with item 5.

---

## 🔵 13. Self-evolution tables are schema-only

`agentkit_evolution_items` and `agentkit_code_generations` are migrated and indexed, and no
domain code reads or writes them. They appear in the README's data model.

Either use them or remove them from the documentation — an unexplained empty subsystem
invites a question you gain nothing by answering.

**Effort:** 10 minutes to document; unbounded to implement.

---

## 🔵 14. `StyleDreamingJob` is never scheduled

`sidekiq.yml` declares an `agentkit_dreaming` queue and `Agentkit::Configuration` has a
`dreaming_cron` default of `0 2 * * *`, but no schedule file registers the job.
`config/recurring.yml` only contains the Rails default example plus a Solid Queue cleanup.

The "the brand learns on its own" claim on the architecture page therefore depends on a job
nobody runs. Either register it with `sidekiq-cron` (already in the Gemfile) or invoke it
manually before the demo:

```bash
bin/rails runner 'StyleDreamingJob.new.perform'
```

Worth doing before recording: it is what makes `pattern` memories with `confidence: 0.90`
appear on the dashboard, which is the visible evidence of the memory loop. It needs item 1
fixed first, since it synthesises via the LLM.

**Effort:** 15 minutes.

---

## Suggested order

1. Item 2 and item 3 — the project must boot from a clean clone.
2. Item 1 — turns the reasoning layer from a claim into a demonstrated fact.
3. Item 12 then item 5 — purge, then generate demo data worth showing.
4. Item 14 — run the dreaming job so brand memory appears.
5. Item 8 — pin demo assets and handle engine errors gracefully.
6. Item 6 and item 7 — make the two numbers the product leans on defensible.
7. Items 4, 10, 11 — hygiene and honest disclosure.

Items 9 and 13 only matter if you intend to keep developing after the hackathon.

---

## Already fixed in this session, for reference

- YouCam integration rewritten against the real v2.0 contract: correct host
  (`yce-api-01.makeupar.com`), correct feature slugs (`skin-tone-analysis`, `skin-analysis`,
  `cloth-v3`), the mandatory File API upload handshake, and per-feature polling. Verified
  live: real colour measurements and a real try-on image.
- `YouCam::ColorTheory` added — sRGB → CIELAB, ITA for skin depth, hue angle for undertone,
  seasonal palette selection. This is the interpretation layer the API does not provide.
- `FakeClient` reworked to emit measured hex colours and run them through the same
  interpretation, so simulated mode exercises real logic.
- Test suite fixed: 6 failures → **31 examples, 0 failures**, with `YOUCAM_MODE` pinned to
  `fake` so tests never hit the network.
- Whole application, prompts, memories, seeds and documentation moved to English.
