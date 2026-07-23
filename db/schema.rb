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

ActiveRecord::Schema[8.1].define(version: 6) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"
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

  create_table "agentkit_agent_suggestions", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.text "description"
    t.jsonb "payload", default: {}, null: false
    t.string "priority", default: "medium", null: false
    t.datetime "resolved_at"
    t.string "source_agent", null: false
    t.string "status", default: "pending", null: false
    t.bigint "suggestable_id"
    t.string "suggestable_type"
    t.string "suggestion_type", null: false
    t.string "title", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["priority"], name: "index_agentkit_suggestions_on_priority"
    t.index ["suggestable_type", "suggestable_id"], name: "index_agentkit_agent_suggestions_on_suggestable"
    t.index ["suggestable_type", "suggestable_id"], name: "index_agentkit_suggestions_on_suggestable"
    t.index ["user_id", "status"], name: "index_agentkit_suggestions_on_user_id_and_status"
    t.index ["user_id"], name: "index_agentkit_agent_suggestions_on_user_id"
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

  create_table "agentkit_memories", force: :cascade do |t|
    t.bigint "account_id"
    t.float "confidence", default: 0.7, null: false
    t.text "content", null: false
    t.datetime "created_at", null: false
    t.vector "embedding", limit: 1536
    t.string "memory_type", default: "observation", null: false
    t.string "source_agent"
    t.string "status", default: "raw", null: false
    t.jsonb "tags", default: [], null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["account_id"], name: "index_agentkit_memories_on_account_id"
    t.index ["confidence"], name: "index_agentkit_memories_on_confidence"
    t.index ["embedding"], name: "index_agentkit_memories_on_embedding_ivfflat", opclass: :vector_cosine_ops, using: :ivfflat
    t.index ["memory_type"], name: "index_agentkit_memories_on_memory_type"
    t.index ["user_id", "status"], name: "index_agentkit_memories_on_user_id_and_status"
    t.index ["user_id"], name: "index_agentkit_memories_on_user_id"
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

  add_foreign_key "agentkit_agent_logs", "users"
  add_foreign_key "agentkit_agent_suggestions", "users"
  add_foreign_key "agentkit_code_generations", "agentkit_evolution_items", column: "evolution_item_id"
  add_foreign_key "agentkit_code_generations", "users"
  add_foreign_key "agentkit_evolution_items", "users"
  add_foreign_key "agentkit_memories", "accounts"
  add_foreign_key "agentkit_memories", "users"
  add_foreign_key "api_usage_counters", "accounts"
  add_foreign_key "consumers", "accounts"
  add_foreign_key "garments", "accounts"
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
