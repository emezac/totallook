# frozen_string_literal: true

# Upgrades an existing agentkit-rails 0.1 schema in place.
#
# The gem's own migrations assume a greenfield install; this one preserves the
# rows already in agentkit_memories and agentkit_agent_suggestions instead of
# dropping them. Run it INSTEAD of `rails agentkit:install:migrations` on an
# app coming from 0.1.
class UpgradeAgentkitToV2 < ActiveRecord::Migration[8.1]
  def up
    enable_extension "pg_trgm"  unless extension_enabled?("pg_trgm")
    # digest() for the dedupe hash backfill lives in pgcrypto.
    enable_extension "pgcrypto" unless extension_enabled?("pgcrypto")

    upgrade_memories
    upgrade_suggestions
    create_v2_tables
    backfill_audit_from_agent_logs
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end

  private

  # ── agentkit_memories ─────────────────────────────────────────────────────
  def upgrade_memories
    # v2 does not require a user: this app authenticates stores by API key, and
    # a memory created from an A2A call has no human behind it.
    change_column_null :agentkit_memories, :user_id, true

    {
      tenant_key: :string, role: :string, importance: :float,
      embedding_status: :string, embedding_model: :string, embedding_dims: :integer,
      content_hash: :string, duplicate_of_id: :bigint,
      recall_count: :integer, last_recalled_at: :datetime, promoted_at: :datetime,
      derived_from_memory_id: :bigint, canonical_memory_id: :bigint,
      superseded_by_id: :bigint, ontological_type: :string,
      run_id: :uuid, expires_at: :datetime, metadata: :jsonb
    }.each do |column, type|
      next if column_exists?(:agentkit_memories, column)

      add_column :agentkit_memories, column, type
    end

    change_column_default :agentkit_memories, :importance,       from: nil, to: 0.5
    change_column_default :agentkit_memories, :recall_count,     from: nil, to: 0
    change_column_default :agentkit_memories, :embedding_status, from: nil, to: "none"
    change_column_default :agentkit_memories, :ontological_type, from: nil, to: "real"
    change_column_default :agentkit_memories, :metadata,         from: nil, to: {}

    # Existing rows: anything with a vector is already "embedded"; the rest keep
    # their history and simply have no vector.
    execute <<~SQL
      UPDATE agentkit_memories
      SET embedding_status = CASE WHEN embedding IS NULL THEN 'none' ELSE 'embedded' END,
          ontological_type = COALESCE(ontological_type, 'real'),
          importance       = COALESCE(importance, 0.5),
          recall_count     = COALESCE(recall_count, 0),
          metadata         = COALESCE(metadata, '{}'::jsonb),
          content_hash     = substring(encode(digest(lower(trim(content)), 'sha256'), 'hex') from 1 for 32)
      WHERE embedding_status IS NULL OR content_hash IS NULL;
    SQL

    # Keyword retrieval path — what makes `level: :keyword` a real mode with
    # zero DashScope calls.
    unless column_exists?(:agentkit_memories, :search_vector)
      execute <<~SQL
        ALTER TABLE agentkit_memories
        ADD COLUMN search_vector tsvector
        GENERATED ALWAYS AS (to_tsvector('simple', coalesce(content, ''))) STORED;
      SQL
      add_index :agentkit_memories, :search_vector, using: :gin
      add_index :agentkit_memories, :content, using: :gin, opclass: :gin_trgm_ops
    end

    add_index :agentkit_memories, %i[tenant_key status] unless index_exists?(:agentkit_memories, %i[tenant_key status])
    add_index :agentkit_memories, :ontological_type      unless index_exists?(:agentkit_memories, :ontological_type)
    add_index :agentkit_memories, :derived_from_memory_id unless index_exists?(:agentkit_memories, :derived_from_memory_id)

    # Partial HNSW: under :on_promotion most rows carry no vector, so the index
    # only covers the ones that do. The 0.1 IVFFlat index indexed everything.
    execute "DROP INDEX IF EXISTS index_agentkit_memories_on_embedding_ivfflat;"
    execute <<~SQL
      CREATE INDEX IF NOT EXISTS idx_agentkit_memories_embedding
      ON agentkit_memories USING hnsw (embedding vector_cosine_ops)
      WHERE embedding IS NOT NULL;
    SQL

    # Tenant scoping: 0.1 only had account_id.
    execute <<~SQL
      UPDATE agentkit_memories SET tenant_key = 'account:' || account_id
      WHERE tenant_key IS NULL AND account_id IS NOT NULL;
    SQL
  end

  # ── agentkit_agent_suggestions → agentkit_suggestions ─────────────────────
  def upgrade_suggestions
    rename_table :agentkit_agent_suggestions, :agentkit_suggestions if table_exists?(:agentkit_agent_suggestions)
    change_column_null :agentkit_suggestions, :user_id, true

    {
      account_id: :bigint, tenant_key: :string, idempotency_key: :string,
      prompt_id: :string, prompt_version: :integer, model: :string,
      run_id: :uuid, gate_key: :string, metadata: :jsonb, expires_at: :datetime
    }.each do |column, type|
      next if column_exists?(:agentkit_suggestions, column)

      add_column :agentkit_suggestions, column, type
    end
    change_column_default :agentkit_suggestions, :metadata, from: nil, to: {}

    add_index :agentkit_suggestions, :gate_key        unless index_exists?(:agentkit_suggestions, :gate_key)
    add_index :agentkit_suggestions, :idempotency_key unless index_exists?(:agentkit_suggestions, :idempotency_key)
  end

  # ── New v2 tables ─────────────────────────────────────────────────────────
  def create_v2_tables
    unless table_exists?(:agentkit_runs)
      create_table :agentkit_runs do |t|
        t.string  :flow_name,    null: false
        t.integer :flow_version, null: false, default: 1
        t.uuid    :run_id,       null: false
        t.string  :status,       null: false, default: "pending"
        t.jsonb   :input,   null: false, default: {}
        t.jsonb   :output,  null: false, default: {}
        t.jsonb   :context, null: false, default: {}
        t.string  :idempotency_key
        t.bigint  :account_id, :user_id
        t.string  :tenant_key
        t.references :subject, polymorphic: true, index: true, null: true
        t.datetime :started_at, :finished_at, :deadline_at
        t.jsonb    :error
        t.integer  :steps_total, :steps_completed, default: 0
        t.decimal  :cost_usd, precision: 12, scale: 6, default: 0.0
        t.timestamps
      end
      add_index :agentkit_runs, :run_id, unique: true
      add_index :agentkit_runs, %i[flow_name status]
      add_index :agentkit_runs, :idempotency_key, unique: true, where: "idempotency_key IS NOT NULL"
    end

    unless table_exists?(:agentkit_run_steps)
      create_table :agentkit_run_steps do |t|
        t.references :run, null: false, foreign_key: { to_table: :agentkit_runs }
        t.string  :step_key, :step_name, :kind, null: false
        t.string  :status, null: false, default: "pending"
        t.integer :position
        t.bigint  :parent_step_id
        t.integer :pending_count
        t.jsonb   :input,  null: false, default: {}
        t.jsonb   :output, null: false, default: {}
        t.jsonb   :attempts, null: false, default: []
        t.integer :attempt_count, default: 0
        t.jsonb   :usage, null: false, default: {}
        t.text    :error
        t.datetime :started_at, :finished_at, :timeout_at
        t.timestamps
      end
      # The idempotency guarantee the whole engine rests on.
      add_index :agentkit_run_steps, %i[run_id step_key], unique: true
      add_index :agentkit_run_steps, :parent_step_id
    end

    unless table_exists?(:agentkit_artifacts)
      create_table :agentkit_artifacts do |t|
        t.references :run, foreign_key: { to_table: :agentkit_runs }, null: true
        t.string :kind, :content_type, :content_hash, :tenant_key
        t.text   :body
        t.jsonb  :metadata, null: false, default: {}
        t.timestamps
      end
    end

    unless table_exists?(:agentkit_decisions)
      create_table :agentkit_decisions do |t|
        t.references :suggestion, foreign_key: { to_table: :agentkit_suggestions }, null: true
        t.string :agent_name, :suggestion_type, :prompt_id, :model
        t.integer :prompt_version
        t.string :decision, :actor, :mode, null: false
        t.string :rejection_code
        t.text   :rejection_note
        t.jsonb  :proposed_payload, :final_payload, null: false, default: {}
        t.float  :edit_distance
        t.integer :time_to_decision_s
        t.string  :outcome
        t.float   :outcome_value
        t.datetime :outcome_at
        t.string  :tenant_key
        t.timestamps
      end
      add_index :agentkit_decisions, %i[agent_name created_at]
      add_index :agentkit_decisions, %i[mode decision]
      add_index :agentkit_decisions, :rejection_code
    end

    unless table_exists?(:agentkit_events)
      create_table :agentkit_events do |t|
        t.string :name, null: false
        t.uuid   :run_id, :trace_id
        t.jsonb  :dims, :measures, null: false, default: {}
        t.bigint :account_id, :user_id
        t.datetime :occurred_at, null: false
        t.timestamps
      end
      add_index :agentkit_events, %i[name occurred_at]
      add_index :agentkit_events, :dims, using: :gin
    end

    unless table_exists?(:agentkit_audit_logs)
      create_table :agentkit_audit_logs do |t|
        t.string   :event_type, null: false
        t.string   :agent_name, :status, :model, :step_key, :tenant_key, :subject_type
        t.text     :prompt_preview
        t.integer  :input_tokens, :output_tokens, :duration_ms
        t.decimal  :cost_usd, precision: 12, scale: 6
        t.jsonb    :payload, null: false, default: {}
        t.uuid     :trace_id, :run_id
        t.bigint   :user_id, :account_id, :subject_id
        t.datetime :occurred_at, null: false
        t.timestamps
      end
      add_index :agentkit_audit_logs, %i[agent_name occurred_at]
      add_index :agentkit_audit_logs, :trace_id
      add_index :agentkit_audit_logs, :run_id
    end

    unless table_exists?(:agentkit_traces)
      create_table :agentkit_traces do |t|
        t.uuid   :trace_id, null: false
        t.string :kind, :trigger, null: false
        t.string :status, null: false, default: "running"
        t.uuid   :run_id
        t.string :tenant_key
        t.jsonb  :meta, null: false, default: {}
        t.datetime :started_at, :finished_at
        t.integer :duration_ms
        t.timestamps
      end
      add_index :agentkit_traces, :trace_id, unique: true

      create_table :agentkit_trace_phases do |t|
        t.references :trace, null: false, foreign_key: { to_table: :agentkit_traces }
        t.integer :position, null: false
        t.string  :name, null: false
        t.jsonb   :data, null: false, default: {}
        t.datetime :occurred_at, null: false
        t.timestamps
      end
    end

    unless table_exists?(:agentkit_metrics)
      create_table :agentkit_metrics do |t|
        t.string :name, :period, null: false
        t.date   :period_start, null: false
        t.jsonb  :dims, null: false, default: {}
        t.integer :count, null: false, default: 0
        t.float  :sum, :min, :max, :p50, :p90, :p95, :p99, :stddev
        t.jsonb  :histogram, null: false, default: {}
        t.timestamps
      end
    end

    unless table_exists?(:agentkit_findings)
      create_table :agentkit_findings do |t|
        t.string :detector, null: false
        t.string :severity, null: false, default: "medium"
        t.string :subject
        t.text   :summary
        t.jsonb  :evidence, null: false, default: {}
        t.string :suggested_level, null: false, default: "n1"
        t.string :status, null: false, default: "open"
        t.timestamps
      end

      create_table :agentkit_experiments do |t|
        t.string :name, :level, :target, null: false
        t.jsonb  :control, :variant, :guardrails, :results, null: false, default: {}
        t.float  :traffic_pct, null: false, default: 10.0
        t.string :bucket_by, null: false, default: "account"
        t.string :status, null: false, default: "draft"
        t.references :finding, foreign_key: { to_table: :agentkit_findings }, null: true
        t.datetime :started_at, :finished_at
        t.timestamps
      end

      create_table :agentkit_golden_cases do |t|
        t.string :agent_name, null: false
        t.bigint :suggestion_id
        t.jsonb  :input, :expected, null: false, default: {}
        t.string :label, :rejection_code
        t.boolean :frozen, null: false, default: false
        t.timestamps
      end

      create_table :agentkit_usage_events do |t|
        t.string  :kind, null: false
        t.string  :model, :agent, :tenant_key
        t.uuid    :run_id
        t.integer :input_tokens, :output_tokens, default: 0
        t.decimal :cost_usd, precision: 12, scale: 6, default: 0.0
        t.datetime :occurred_at, null: false
        t.timestamps
      end
    end
  end

  # The 0.1 agent log is the ancestor of the v2 audit trail — carry it over
  # instead of leaving the history stranded in an orphan table.
  def backfill_audit_from_agent_logs
    return unless table_exists?(:agentkit_agent_logs)

    execute <<~SQL
      INSERT INTO agentkit_audit_logs
        (event_type, agent_name, status, prompt_preview, input_tokens, cost_usd,
         duration_ms, payload, user_id, occurred_at, created_at, updated_at)
      SELECT COALESCE(event_type, 'legacy'), agent_name, status, prompt_preview,
             tokens_used, cost_usd, duration_ms, COALESCE(payload, '{}'::jsonb),
             user_id, created_at, created_at, created_at
      FROM agentkit_agent_logs;
    SQL
  end
end
