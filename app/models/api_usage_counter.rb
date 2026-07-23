# frozen_string_literal: true

# Per-account request counters, bucketed by time window. Backed by a single
# Postgres UPSERT so increments are atomic and race-safe across web processes.
class ApiUsageCounter < ApplicationRecord
  belongs_to :account

  KINDS = %w[day minute].freeze

  # Atomically increment the (account, kind, key) counter and return the new
  # post-increment value.
  def self.bump!(account_id, kind, key)
    sql = sanitize_sql_array([<<~SQL, account_id, kind, key])
      INSERT INTO api_usage_counters (account_id, window_kind, window_key, count, created_at, updated_at)
      VALUES (?, ?, ?, 1, now(), now())
      ON CONFLICT (account_id, window_kind, window_key)
      DO UPDATE SET count = api_usage_counters.count + 1, updated_at = now()
      RETURNING count
    SQL
    connection.exec_query(sql).first["count"]
  end

  # Current value without incrementing (0 if the window has no row yet).
  def self.current(account_id, kind, key)
    where(account_id: account_id, window_kind: kind, window_key: key).pick(:count) || 0
  end
end
