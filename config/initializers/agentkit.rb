# frozen_string_literal: true

require "agentkit"

# ════════════════════════════════════════════════════════════════════════════
# TotalLook · AgentKit v2
# ════════════════════════════════════════════════════════════════════════════
# What used to be here and is gone now:
#
#   * 28 lines registering Qwen models into RubyLLM.models by hand. The
#     :openai_compatible adapter does that itself.
#   * AGENTKIT_MEMORY=off. Memory was disabled wholesale because every
#     memorize! scheduled a DashScope embedding — which also threw away the
#     audit trail. v2 separates storing from vectorising, so we keep the
#     history and pay only for what actually gets searched.
# ════════════════════════════════════════════════════════════════════════════

qwen_api_key  = ENV["QWENCLOUD_TOKEN"] || ENV["DASHSCOPE_API_KEY"]
qwen_base_url = ENV["QWEN_BASE_URL"] || "https://dashscope-intl.aliyuncs.com/compatible-mode/v1"
qwen_model    = ENV["QWEN_MODEL"].presence || "qwen3.7-plus"

Agentkit.configure do |config|
  config.domain_name    = "TotalLook"
  config.primary_entity = :consumer
  config.multi_tenant   = true

  # ── LLM: one adapter, no manual model registry ───────────────────────────
  config.llm.adapter        = :openai_compatible
  config.llm.api_base       = qwen_base_url
  config.llm.openai_api_key = qwen_api_key

  config.llm.profiles[:fast]    = Agentkit::ModelProfile.new(model: "qwen-flash", temperature: 0.3)
  config.llm.profiles[:default] = Agentkit::ModelProfile.new(model: qwen_model, fallback: :fast)
  config.llm.profiles[:complex] = Agentkit::ModelProfile.new(model: qwen_model, fallback: :default)
  config.llm.profiles[:vision]  = Agentkit::ModelProfile.new(model: qwen_model)

  # ── Memory: on, but paying only for what is actually searched ────────────
  # `:hybrid` filters candidates in SQL and only reranks with vectors, so a
  # styling API gets useful recall without a vector per diagnosis.
  config.memory.level               = :hybrid
  config.memory.embedding.model     = "text-embedding-v3"
  # DashScope's v3 accepts only [512, 768, 1024]. The gem defaults to 1536,
  # which is OpenAI's shape and which this engine rejects outright — so every
  # vector write failed silently until the first batch flush.
  config.memory.embedding.dimensions = 1024
  config.memory.embedding.policy    = :on_promotion  # only insights/patterns get a vector
  config.memory.embedding.dedupe    = true           # identical observations are frequent here
  config.memory.query.cache         = true
  config.memory.dreaming.clustering = :batch_embed   # one batched call per cycle
  config.memory.dreaming.cron       = "0 3 * * *"

  # Per-tenant ceiling: a starter store cannot run up a DashScope bill.
  config.memory.budget.embeddings_per_day = { tenant: 2_000, global: 20_000 }
  config.memory.budget.on_exceeded        = :degrade # keep answering in keyword mode
  config.memory.per_tenant = lambda do |account|
    account.respond_to?(:plan) && account.plan == "starter" ? { level: :keyword } : {}
  end

  # ── HITL ─────────────────────────────────────────────────────────────────
  config.hitl.level = :advisory
  config.hitl.auto_apply_delays = { "stylist_review" => 6 * 3600 }

  # ── A2A: the card is generated from the capability registry ──────────────
  config.a2a.enabled     = true
  config.a2a.base_url    = ENV.fetch("AGENTKIT_BASE_URL", "https://totallook.example")
  config.a2a.description = "Facial colour analysis, inclusive garment selection and virtual try-on."
  # Stores authenticate with the key already stored on their Account.
  config.a2a.key_resolver = ->(key) { Account.find_by(a2a_key: key) }

  # ── Telemetry / factory: observe from day 0 ──────────────────────────────
  config.telemetry.enabled = true
  config.factory.mode      = :observe
end

# DashScope pricing (USD per 1M tokens) so cost_usd is real rather than zero.
Agentkit::LLM::Pricing.register(qwen_model,          input: 0.40, output: 1.20)
Agentkit::LLM::Pricing.register("qwen-flash",        input: 0.05, output: 0.20)
Agentkit::LLM::Pricing.register("text-embedding-v3", input: 0.02)

# What happens when a stylist approves a review. v0.1 needed a service class
# wrapping HITLEngine.approve with a block; handlers are first-class now.
Agentkit::HITL.on("stylist_review") do |suggestion|
  recommendation = TotalLookRecommendation.find_by(id: suggestion.payload["recommendation_id"])
  next if recommendation.nil?

  if (sku = suggestion.payload["override_sku"]).present?
    garment = recommendation.account.garments.find_by(sku: sku)
    recommendation.update!(
      garment:   garment || recommendation.garment,
      rationale: suggestion.payload["override_rationale"].presence || recommendation.rationale,
      status:    "delivered_overridden"
    )
  else
    recommendation.update!(status: "delivered")
  end
end

# Capabilities are registered on every code load, so a change in
# app/capabilities/ takes effect without restarting in development.
Rails.application.config.to_prepare do
  TotalLookCapabilities.register_all
end

# ── PerfectCorp Camera Kit ───────────────────────────────────────────────────
# Deliberately a SEPARATE credential from YOUCAM_API.
#
# YOUCAM_API is a server-to-server bearer token: it authenticates our backend
# against the AI APIs and must never reach a browser. The JS Camera Kit runs in
# the shopper's page, so it needs its own licence key — issued per allowed
# domain precisely so that exposing it is harmless.
#
# Without PERFECTCORP_CAMERA_KIT_KEY the guided capture falls back to the
# platform camera, which reports honestly that it could not verify the face.
Rails.application.config.x.camera_kit = ActiveSupport::OrderedOptions.new.tap do |ck|
  ck.license_key = ENV["PERFECTCORP_CAMERA_KIT_KEY"].presence
  ck.sdk_url     = ENV.fetch("PERFECTCORP_SDK_URL",
                             "https://plugins-media.makeupar.com/v2.5-camera-kit/sdk.js")
  ck.enabled     = ck.license_key.present?
end
