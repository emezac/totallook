# frozen_string_literal: true

# The column was vector(1536) — the gem's default, which is OpenAI-shaped.
# This app embeds with DashScope's text-embedding-v3, and that engine accepts
# only [512, 768, 1024]. Asking for 1536 is rejected outright:
#
#   dimension for embedding v3 is invalid, its value should be in [512, 768, 1024]
#
# So every vector write failed. It went unnoticed because the embedding policy
# is :on_promotion — nothing had been promoted yet — and because :hybrid recall
# skips the vector rerank entirely when no record carries one, degrading to
# keyword search without saying so.
#
# Safe to resize in place: no row has an embedding.
class ResizeMemoryEmbeddingsTo1024 < ActiveRecord::Migration[8.1]
  INDEX = "idx_agentkit_memories_embedding"

  def up
    embedded = execute("SELECT count(*) FROM agentkit_memories WHERE embedding IS NOT NULL").first["count"].to_i
    if embedded.positive?
      raise ActiveRecord::IrreversibleMigration,
            "#{embedded} memories already carry a 1536d vector. Re-embed them before resizing."
    end

    remove_index :agentkit_memories, name: INDEX, if_exists: true
    change_column :agentkit_memories, :embedding, :vector, limit: 1024
    add_index :agentkit_memories, :embedding, using: :hnsw, opclass: :vector_cosine_ops, name: INDEX
  end

  def down
    remove_index :agentkit_memories, name: INDEX, if_exists: true
    change_column :agentkit_memories, :embedding, :vector, limit: 1536
    add_index :agentkit_memories, :embedding, using: :hnsw, opclass: :vector_cosine_ops, name: INDEX
  end
end
