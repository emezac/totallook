# frozen_string_literal: true

class CreateApiUsageCounters < ActiveRecord::Migration[8.0]
  def change
    create_table :api_usage_counters do |t|
      t.references :account, null: false, foreign_key: true
      t.string  :window_kind, null: false          # "day" | "minute"
      t.string  :window_key,  null: false          # e.g. "2026-07-22" or "2026-07-22T18:31"
      t.integer :count, null: false, default: 0
      t.timestamps
      t.index %i[account_id window_kind window_key], unique: true, name: "index_usage_counters_on_account_window"
    end
  end
end
