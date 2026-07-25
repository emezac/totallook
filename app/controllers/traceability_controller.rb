# frozen_string_literal: true

# Still on v0.1's vocabulary until now: AgentLog, AgentSuggestion, and Memory
# treated as an ActiveRecord scope. v2 renamed all three, and the page had
# been raising NameError ever since the migration.
#
#   Agentkit::AgentLog        → Agentkit::AuditRecord   (append-only, with
#                               trace_id/run_id/step_key correlation)
#   Agentkit::AgentSuggestion → Agentkit::SuggestionRecord
#   Agentkit::Memory          → a module, not a model. Agentkit::MemoryRecord
#                               is the ActiveRecord store's own model, which is
#                               what an admin view over a database wants.
class TraceabilityController < ApplicationController
  AUDIT_WINDOW      = 50
  MEMORY_WINDOW     = 30
  SUGGESTION_WINDOW = 20

  def index
    # Ordered by occurred_at: audit rows carry when the thing happened, which
    # is not necessarily when the row was written.
    @agent_logs  = Agentkit::AuditRecord.order(occurred_at: :desc).limit(AUDIT_WINDOW).to_a
    @memories    = Agentkit::MemoryRecord.order(created_at: :desc).limit(MEMORY_WINDOW).to_a
    @suggestions = Agentkit::SuggestionRecord.order(created_at: :desc).limit(SUGGESTION_WINDOW).to_a
    @recommendations = TotalLookRecommendation.includes(:consumer, :garment, :skin_profile, :vto_result)
                                              .order(created_at: :desc).limit(20).to_a

    @stats = stats
  end

  private

  # Global, not scoped to the windows shown below — and counted in SQL rather
  # than by loading the tables.
  def stats
    {
      total_invocations: Agentkit::AuditRecord.count,
      successful:        Agentkit::AuditRecord.where(status: "completed").count,
      # The model's own scope, so "error" counts as failed too.
      failed:            Agentkit::AuditRecord.failed.count,
      memories_stored:   Agentkit::Memory.count,
      pending_hitl:      Agentkit::SuggestionRecord.pending.count,
      # v2 prices input and output separately; the total is what this shows.
      tokens_used:       Agentkit::AuditRecord.total_tokens,
      cost_usd:          Agentkit::AuditRecord.total_cost_usd
    }
  end
end
