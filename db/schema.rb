# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_07_25_032122) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"
  enable_extension "pg_trgm"
  enable_extension "pgcrypto"
  enable_extension "vector"

  create_table "accounts", force: :cascade do |t|
    t.string "a2a_key", null: false
    t.jsonb "brand_settings", default: {}
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.string "plan", default: "starter"
    t.string "slug", null: false
    t.datetime "updated_at", null: false
    t.index ["a2a_key"], name: "index_accounts_on_a2a_key", unique: true
    t.index ["slug"], name: "index_accounts_on_slug", unique: true
  end

  create_table "active_storage_attachments", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.bigint "record_id", null: false
    t.string "record_type", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.string "content_type"
    t.datetime "created_at", null: false
    t.string "filename", null: false
    t.string "key", null: false
    t.text "metadata"
    t.string "service_name", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "agentkit_agent_logs", force: :cascade do |t|
    t.string "agent_name", null: false
    t.float "cost_usd"
    t.datetime "created_at", null: false
    t.integer "duration_ms"
    t.string "event_type"
    t.jsonb "payload", default: {}, null: false
    t.text "prompt_preview"
    t.string "status"
    t.integer "tokens_used"
    t.datetime "updated_at", null: false
    t.bigint "user_id"
    t.index ["agent_name", "created_at"], name: "index_agentkit_agent_logs_on_agent_name_and_created_at"
    t.index ["event_type"], name: "index_agentkit_agent_logs_on_event_type"
    t.index ["status"], name: "index_agentkit_agent_logs_on_status"
    t.index ["user_id"], name: "index_agentkit_agent_logs_on_user_id"
  end

  create_table "agentkit_artifacts", force: :cascade do |t|
    t.text "body"
    t.string "content_hash"
    t.string "content_type"
    t.datetime "created_at", null: false
    t.string "kind"
    t.jsonb "metadata", default: {}, null: false
    t.bigint "run_id"
    t.string "tenant_key"
    t.datetime "updated_at", null: false
    t.index ["run_id"], name: "index_agentkit_artifacts_on_run_id"
  end

  create_table "agentkit_audit_logs", force: :cascade do |t|
    t.bigint "account_id"
    t.string "agent_name"
    t.decimal "cost_usd", precision: 12, scale: 6
    t.datetime "created_at", null: false
    t.integer "duration_ms"
    t.string "event_type", null: false
    t.integer "input_tokens"
    t.string "model"
    t.datetime "occurred_at", null: false
    t.integer "output_tokens"
    t.jsonb "payload", default: {}, null: false
    t.text "prompt_preview"
    t.uuid "run_id"
    t.string "status"
    t.string "step_key"
    t.bigint "subject_id"
    t.string "subject_type"
    t.string "tenant_key"
    t.uuid "trace_id"
    t.datetime "updated_at", null: false
    t.bigint "user_id"
    t.index ["agent_name", "occurred_at"], name: "index_agentkit_audit_logs_on_agent_name_and_occurred_at"
    t.index ["run_id"], name: "index_agentkit_audit_logs_on_run_id"
    t.index ["trace_id"], name: "index_agentkit_audit_logs_on_trace_id"
  end

  create_table "agentkit_code_generations", force: :cascade do |t|
    t.datetime "applied_at"
    t.datetime "created_at", null: false
    t.bigint "evolution_item_id", null: false
    t.text "explanation"
    t.text "generated_code"
    t.string "status", default: "draft", null: false
    t.string "target_file", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["evolution_item_id", "status"], name: "index_agentkit_code_gens_on_evolution_item_and_status"
    t.index ["evolution_item_id"], name: "index_agentkit_code_generations_on_evolution_item_id"
    t.index ["user_id"], name: "index_agentkit_code_generations_on_user_id"
  end

  create_table "agentkit_decisions", force: :cascade do |t|
    t.string "actor", null: false
    t.string "agent_name"
    t.datetime "created_at", null: false
    t.string "decision", null: false
    t.float "edit_distance"
    t.jsonb "final_payload", default: {}, null: false
    t.string "mode", null: false
    t.string "model"
    t.string "outcome"
    t.datetime "outcome_at"
    t.float "outcome_value"
    t.string "prompt_id"
    t.integer "prompt_version"
    t.jsonb "proposed_payload", default: {}, null: false
    t.string "rejection_code"
    t.text "rejection_note"
    t.bigint "suggestion_id"
    t.string "suggestion_type"
    t.string "tenant_key"
    t.integer "time_to_decision_s"
    t.datetime "updated_at", null: false
    t.index ["agent_name", "created_at"], name: "index_agentkit_decisions_on_agent_name_and_created_at"
    t.index ["mode", "decision"], name: "index_agentkit_decisions_on_mode_and_decision"
    t.index ["rejection_code"], name: "index_agentkit_decisions_on_rejection_code"
    t.index ["suggestion_id"], name: "index_agentkit_decisions_on_suggestion_id"
  end

  create_table "agentkit_events", force: :cascade do |t|
    t.bigint "account_id"
    t.datetime "created_at", null: false
    t.jsonb "dims", default: {}, null: false
    t.jsonb "measures", default: {}, null: false
    t.string "name", null: false
    t.datetime "occurred_at", null: false
    t.uuid "run_id"
    t.uuid "trace_id"
    t.datetime "updated_at", null: false
    t.bigint "user_id"
    t.index ["dims"], name: "index_agentkit_events_on_dims", using: :gin
    t.index ["name", "occurred_at"], name: "index_agentkit_events_on_name_and_occurred_at"
  end

  create_table "agentkit_evolution_items", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.text "description"
    t.string "item_type"
    t.string "priority"
    t.text "rationale"
    t.string "status", default: "pending", null: false
    t.string "title", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["item_type"], name: "index_agentkit_evolution_items_on_item_type"
    t.index ["user_id", "status"], name: "index_agentkit_evolution_items_on_user_id_and_status"
    t.index ["user_id"], name: "index_agentkit_evolution_items_on_user_id"
  end

  create_table "agentkit_experiments", force: :cascade do |t|
    t.string "bucket_by", default: "account", null: false
    t.jsonb "control", default: {}, null: false
    t.datetime "created_at", null: false
    t.bigint "finding_id"
    t.datetime "finished_at"
    t.jsonb "guardrails", default: {}, null: false
    t.string "level", null: false
    t.string "name", null: false
    t.jsonb "results", default: {}, null: false
    t.datetime "started_at"
    t.string "status", default: "draft", null: false
    t.string "target", null: false
    t.float "traffic_pct", default: 10.0, null: false
    t.datetime "updated_at", null: false
    t.jsonb "variant", default: {}, null: false
    t.index ["finding_id"], name: "index_agentkit_experiments_on_finding_id"
  end

  create_table "agentkit_findings", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "detector", null: false
    t.jsonb "evidence", default: {}, null: false
    t.string "severity", default: "medium", null: false
    t.string "status", default: "open", null: false
    t.string "subject"
    t.string "suggested_level", default: "n1", null: false
    t.text "summary"
    t.datetime "updated_at", null: false
  end

  create_table "agentkit_golden_cases", force: :cascade do |t|
    t.string "agent_name", null: false
    t.datetime "created_at", null: false
    t.jsonb "expected", default: {}, null: false
    t.boolean "frozen", default: false, null: false
    t.jsonb "input", default: {}, null: false
    t.string "label"
    t.string "rejection_code"
    t.bigint "suggestion_id"
    t.datetime "updated_at", null: false
  end

  create_table "agentkit_memories", force: :cascade do |t|
    t.bigint "account_id"
    t.bigint "canonical_memory_id"
    t.float "confidence", default: 0.7, null: false
    t.text "content", null: false
    t.string "content_hash"
    t.datetime "created_at", null: false
    t.bigint "derived_from_memory_id"
    t.bigint "duplicate_of_id"
    t.vector "embedding", limit: 1536
    t.integer "embedding_dims"
    t.string "embedding_model"
    t.string "embedding_status", default: "none"
    t.datetime "expires_at"
    t.float "importance", default: 0.5
    t.datetime "last_recalled_at"
    t.string "memory_type", default: "observation", null: false
    t.jsonb "metadata", default: {}
    t.string "ontological_type", default: "real"
    t.datetime "promoted_at"
    t.integer "recall_count", default: 0
    t.string "role"
    t.uuid "run_id"
    t.virtual "search_vector", type: :tsvector, as: "to_tsvector('simple'::regconfig, COALESCE(content, ''::text))", stored: true
    t.string "source_agent"
    t.string "status", default: "raw", null: false
    t.bigint "superseded_by_id"
    t.jsonb "tags", default: [], null: false
    t.string "tenant_key"
    t.datetime "updated_at", null: false
    t.bigint "user_id"
    t.index ["account_id"], name: "index_agentkit_memories_on_account_id"
    t.index ["confidence"], name: "index_agentkit_memories_on_confidence"
    t.index ["content"], name: "index_agentkit_memories_on_content", opclass: :gin_trgm_ops, using: :gin
    t.index ["derived_from_memory_id"], name: "index_agentkit_memories_on_derived_from_memory_id"
    t.index ["embedding"], name: "idx_agentkit_memories_embedding", opclass: :vector_cosine_ops, where: "(embedding IS NOT NULL)", using: :hnsw
    t.index ["memory_type"], name: "index_agentkit_memories_on_memory_type"
    t.index ["ontological_type"], name: "index_agentkit_memories_on_ontological_type"
    t.index ["search_vector"], name: "index_agentkit_memories_on_search_vector", using: :gin
    t.index ["tenant_key", "status"], name: "index_agentkit_memories_on_tenant_key_and_status"
    t.index ["user_id", "status"], name: "index_agentkit_memories_on_user_id_and_status"
    t.index ["user_id"], name: "index_agentkit_memories_on_user_id"
  end

  create_table "agentkit_metrics", force: :cascade do |t|
    t.integer "count", default: 0, null: false
    t.datetime "created_at", null: false
    t.jsonb "dims", default: {}, null: false
    t.jsonb "histogram", default: {}, null: false
    t.float "max"
    t.float "min"
    t.string "name", null: false
    t.float "p50"
    t.float "p90"
    t.float "p95"
    t.float "p99"
    t.string "period", null: false
    t.date "period_start", null: false
    t.float "stddev"
    t.float "sum"
    t.datetime "updated_at", null: false
  end

  create_table "agentkit_run_steps", force: :cascade do |t|
    t.integer "attempt_count", default: 0
    t.jsonb "attempts", default: [], null: false
    t.datetime "created_at", null: false
    t.text "error"
    t.datetime "finished_at"
    t.jsonb "input", default: {}, null: false
    t.string "kind", null: false
    t.jsonb "output", default: {}, null: false
    t.bigint "parent_step_id"
    t.integer "pending_count"
    t.integer "position"
    t.bigint "run_id", null: false
    t.datetime "started_at"
    t.string "status", default: "pending", null: false
    t.string "step_key", null: false
    t.string "step_name", null: false
    t.datetime "timeout_at"
    t.datetime "updated_at", null: false
    t.jsonb "usage", default: {}, null: false
    t.index ["parent_step_id"], name: "index_agentkit_run_steps_on_parent_step_id"
    t.index ["run_id", "step_key"], name: "index_agentkit_run_steps_on_run_id_and_step_key", unique: true
    t.index ["run_id"], name: "index_agentkit_run_steps_on_run_id"
  end

  create_table "agentkit_runs", force: :cascade do |t|
    t.bigint "account_id"
    t.jsonb "context", default: {}, null: false
    t.decimal "cost_usd", precision: 12, scale: 6, default: "0.0"
    t.datetime "created_at", null: false
    t.datetime "deadline_at"
    t.jsonb "error"
    t.datetime "finished_at"
    t.string "flow_name", null: false
    t.integer "flow_version", default: 1, null: false
    t.string "idempotency_key"
    t.jsonb "input", default: {}, null: false
    t.jsonb "output", default: {}, null: false
    t.uuid "run_id", null: false
    t.datetime "started_at"
    t.string "status", default: "pending", null: false
    t.integer "steps_completed", default: 0
    t.integer "steps_total", default: 0
    t.bigint "subject_id"
    t.string "subject_type"
    t.string "tenant_key"
    t.datetime "updated_at", null: false
    t.bigint "user_id"
    t.index ["flow_name", "status"], name: "index_agentkit_runs_on_flow_name_and_status"
    t.index ["idempotency_key"], name: "index_agentkit_runs_on_idempotency_key", unique: true, where: "(idempotency_key IS NOT NULL)"
    t.index ["run_id"], name: "index_agentkit_runs_on_run_id", unique: true
    t.index ["subject_type", "subject_id"], name: "index_agentkit_runs_on_subject"
  end

  create_table "agentkit_suggestions", force: :cascade do |t|
    t.bigint "account_id"
    t.datetime "created_at", null: false
    t.text "description"
    t.datetime "expires_at"
    t.string "gate_key"
    t.string "idempotency_key"
    t.jsonb "metadata", default: {}
    t.string "model"
    t.jsonb "payload", default: {}, null: false
    t.string "priority", default: "medium", null: false
    t.string "prompt_id"
    t.integer "prompt_version"
    t.datetime "resolved_at"
    t.uuid "run_id"
    t.string "source_agent", null: false
    t.string "status", default: "pending", null: false
    t.bigint "suggestable_id"
    t.string "suggestable_type"
    t.string "suggestion_type", null: false
    t.string "tenant_key"
    t.string "title", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id"
    t.index ["gate_key"], name: "index_agentkit_suggestions_on_gate_key"
    t.index ["idempotency_key"], name: "index_agentkit_suggestions_on_idempotency_key"
    t.index ["priority"], name: "index_agentkit_suggestions_on_priority"
    t.index ["suggestable_type", "suggestable_id"], name: "index_agentkit_agent_suggestions_on_suggestable"
    t.index ["suggestable_type", "suggestable_id"], name: "index_agentkit_suggestions_on_suggestable"
    t.index ["user_id", "status"], name: "index_agentkit_suggestions_on_user_id_and_status"
    t.index ["user_id"], name: "index_agentkit_suggestions_on_user_id"
  end

  create_table "agentkit_trace_phases", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.jsonb "data", default: {}, null: false
    t.string "name", null: false
    t.datetime "occurred_at", null: false
    t.integer "position", null: false
    t.bigint "trace_id", null: false
    t.datetime "updated_at", null: false
    t.index ["trace_id"], name: "index_agentkit_trace_phases_on_trace_id"
  end

  create_table "agentkit_traces", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.integer "duration_ms"
    t.datetime "finished_at"
    t.string "kind", null: false
    t.jsonb "meta", default: {}, null: false
    t.uuid "run_id"
    t.datetime "started_at"
    t.string "status", default: "running", null: false
    t.string "tenant_key"
    t.uuid "trace_id", null: false
    t.string "trigger", null: false
    t.datetime "updated_at", null: false
    t.index ["trace_id"], name: "index_agentkit_traces_on_trace_id", unique: true
  end

  create_table "agentkit_usage_events", force: :cascade do |t|
    t.string "agent"
    t.decimal "cost_usd", precision: 12, scale: 6, default: "0.0"
    t.datetime "created_at", null: false
    t.integer "input_tokens", default: 0
    t.string "kind", null: false
    t.string "model"
    t.datetime "occurred_at", null: false
    t.integer "output_tokens", default: 0
    t.uuid "run_id"
    t.string "tenant_key"
    t.datetime "updated_at", null: false
  end

  create_table "api_usage_counters", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.integer "count", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "window_key", null: false
    t.string "window_kind", null: false
    t.index ["account_id", "window_kind", "window_key"], name: "index_usage_counters_on_account_window", unique: true
    t.index ["account_id"], name: "index_api_usage_counters_on_account_id"
  end

  create_table "consumers", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.jsonb "adaptive_details", default: {}
    t.boolean "adaptive_needs", default: false
    t.jsonb "body_measurements", default: {}
    t.datetime "created_at", null: false
    t.string "external_ref"
    t.string "fit_preference"
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_consumers_on_account_id"
  end

  create_table "garments", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.boolean "adaptive_friendly", default: false
    t.string "category"
    t.datetime "created_at", null: false
    t.string "image_url"
    t.string "name"
    t.string "primary_color_hex"
    t.jsonb "size_chart", default: {}
    t.string "sku", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "sku"], name: "index_garments_on_account_id_and_sku", unique: true
    t.index ["account_id"], name: "index_garments_on_account_id"
  end

  create_table "skin_captures", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.datetime "analysed_at"
    t.jsonb "attestation", default: {}, null: false
    t.bigint "consumer_id"
    t.datetime "created_at", null: false
    t.string "failure_reason"
    t.string "failure_strictness"
    t.string "image_url"
    t.bigint "skin_profile_id"
    t.string "source", default: "url", null: false
    t.string "status", default: "unverified", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "created_at"], name: "index_skin_captures_on_account_id_and_created_at"
    t.index ["account_id"], name: "index_skin_captures_on_account_id"
    t.index ["consumer_id"], name: "index_skin_captures_on_consumer_id"
    t.index ["failure_reason"], name: "index_skin_captures_on_failure_reason"
    t.index ["source", "status"], name: "index_skin_captures_on_source_and_status"
  end

  create_table "skin_profiles", force: :cascade do |t|
    t.datetime "analyzed_at"
    t.bigint "consumer_id", null: false
    t.datetime "created_at", null: false
    t.jsonb "raw_youcam_response", default: {}
    t.string "seasonal_palette"
    t.jsonb "skin_concerns", default: []
    t.string "undertone"
    t.datetime "updated_at", null: false
    t.index ["consumer_id"], name: "index_skin_profiles_on_consumer_id"
  end

  create_table "total_look_recommendations", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "consumer_id", null: false
    t.datetime "created_at", null: false
    t.bigint "garment_id", null: false
    t.text "rationale"
    t.bigint "skin_profile_id"
    t.string "status", default: "delivered"
    t.datetime "updated_at", null: false
    t.bigint "vto_result_id"
    t.index ["account_id"], name: "index_total_look_recommendations_on_account_id"
    t.index ["consumer_id"], name: "index_total_look_recommendations_on_consumer_id"
    t.index ["garment_id"], name: "index_total_look_recommendations_on_garment_id"
    t.index ["skin_profile_id"], name: "index_total_look_recommendations_on_skin_profile_id"
    t.index ["vto_result_id"], name: "index_total_look_recommendations_on_vto_result_id"
  end

  create_table "users", force: :cascade do |t|
    t.bigint "account_id"
    t.datetime "created_at", null: false
    t.string "email", null: false
    t.string "password_digest"
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_users_on_account_id"
    t.index ["email"], name: "index_users_on_email", unique: true
  end

  create_table "vto_results", force: :cascade do |t|
    t.bigint "consumer_id", null: false
    t.datetime "created_at", null: false
    t.float "fit_confidence"
    t.bigint "garment_id", null: false
    t.jsonb "raw_youcam_response", default: {}
    t.string "try_on_image_url"
    t.datetime "updated_at", null: false
    t.index ["consumer_id"], name: "index_vto_results_on_consumer_id"
    t.index ["garment_id"], name: "index_vto_results_on_garment_id"
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "agentkit_agent_logs", "users"
  add_foreign_key "agentkit_artifacts", "agentkit_runs", column: "run_id"
  add_foreign_key "agentkit_code_generations", "agentkit_evolution_items", column: "evolution_item_id"
  add_foreign_key "agentkit_code_generations", "users"
  add_foreign_key "agentkit_decisions", "agentkit_suggestions", column: "suggestion_id"
  add_foreign_key "agentkit_evolution_items", "users"
  add_foreign_key "agentkit_experiments", "agentkit_findings", column: "finding_id"
  add_foreign_key "agentkit_memories", "accounts"
  add_foreign_key "agentkit_memories", "users"
  add_foreign_key "agentkit_run_steps", "agentkit_runs", column: "run_id"
  add_foreign_key "agentkit_suggestions", "users"
  add_foreign_key "agentkit_trace_phases", "agentkit_traces", column: "trace_id"
  add_foreign_key "api_usage_counters", "accounts"
  add_foreign_key "consumers", "accounts"
  add_foreign_key "garments", "accounts"
  add_foreign_key "skin_captures", "accounts"
  add_foreign_key "skin_captures", "consumers"
  add_foreign_key "skin_profiles", "consumers"
  add_foreign_key "total_look_recommendations", "accounts"
  add_foreign_key "total_look_recommendations", "consumers"
  add_foreign_key "total_look_recommendations", "garments"
  add_foreign_key "total_look_recommendations", "skin_profiles"
  add_foreign_key "total_look_recommendations", "vto_results"
  add_foreign_key "users", "accounts"
  add_foreign_key "vto_results", "consumers"
  add_foreign_key "vto_results", "garments"
end
