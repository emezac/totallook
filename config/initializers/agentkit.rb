# frozen_string_literal: true

require "agentkit"
require "ruby_llm"

# ════════════════════════════════════════════════════════════════════════════
# QWEN CLOUD / DASHSCOPE — LLM provider for TotalLook
# ════════════════════════════════════════════════════════════════════════════
# agentkit-rails llama internamente a RubyLLM.chat / RubyLLM.embed. Qwen Cloud
# expone un endpoint compatible con OpenAI, así que apuntamos el provider
# "openai" de ruby_llm hacia DashScope y registramos los modelos Qwen.
# ════════════════════════════════════════════════════════════════════════════

qwen_api_key  = ENV["QWENCLOUD_TOKEN"] || ENV["DASHSCOPE_API_KEY"]
qwen_base_url = ENV["QWEN_BASE_URL"] || "https://dashscope-intl.aliyuncs.com/compatible-mode/v1"
qwen_model    = ENV["QWEN_MODEL"].presence || "qwen3.7-plus"

# Registrar modelos Qwen en RubyLLM, mapeados al provider OpenAI-compatible.
[
  { id: "qwen-flash",        name: "Qwen Flash",             provider: "openai" },
  { id: "qwen-plus",         name: "Qwen Plus",              provider: "openai" },
  { id: qwen_model,          name: "Qwen (#{qwen_model})",   provider: "openai" },
  # Modelo de embeddings dedicado de DashScope (NO es un modelo de chat)
  { id: "text-embedding-v3", name: "Qwen Text Embedding v3", provider: "openai" }
].uniq { |m| m[:id] }.each do |model_data|
  unless RubyLLM.models.any? { |m| m.id == model_data[:id] }
    RubyLLM.models.all << RubyLLM::Model::Info.new(model_data)
  end
end

# Memory / RAG is OPT-IN on this platform. Vector recall adds little value for
# a stateless styling API, and every memorize! otherwise schedules a DashScope
# embedding job. Enable with AGENTKIT_MEMORY=on to turn on the :rag feature and
# the nightly dreaming/consolidation cron.
memory_enabled = ENV.fetch("AGENTKIT_MEMORY", "off").to_s.downcase == "on"

Agentkit.configure do |config|
  config.domain_name    = "TotalLook"
  config.primary_entity = :consumer
  config.multi_tenant   = true
  config.hitl_level     = :advisory
  config.a2a_enabled    = true
  config.a2a_secret_key = nil

  # ── Memory / RAG (off by default — see memorize! gate in ApplicationAgent) ─
  config.features      = memory_enabled ? [:rag] : []
  config.dreaming_cron = memory_enabled ? "0 3 * * *" : nil

  # ── Modelos LLM: todos apuntan a Qwen vía provider OpenAI ────────────────
  config.llm_fast_model    = "qwen-flash"
  config.llm_default_model = qwen_model
  config.llm_complex_model = qwen_model
  config.llm_code_model    = qwen_model
  config.llm_vision_model  = qwen_model
  config.embedding_model   = "text-embedding-v3"

  # ── Credenciales Qwen (vía cliente OpenAI-compatible) ────────────────────
  config.openai_api_key = qwen_api_key

  # ── Bloqueo explícito: nada de Gemini / Anthropic ────────────────────────
  config.google_api_key    = nil
  config.anthropic_api_key = nil
end

# Configurar el gem RubyLLM para usar Qwen Cloud vía provider OpenAI.
RubyLLM.configure do |config|
  config.openai_api_key         = qwen_api_key
  config.openai_api_base        = qwen_base_url
  config.openai_use_system_role = true
end
