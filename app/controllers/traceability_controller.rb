# frozen_string_literal: true

# Still on v0.1's vocabulary until recently: AgentLog, AgentSuggestion, and
# Memory treated as an ActiveRecord scope. v2 renamed all three, and the page
# had been raising NameError ever since the migration.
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

  # The stats used to be all-time, which means they only ever got less
  # informative. This app carries ten failures from a configuration that no
  # longer exists — Gemini and Anthropic keys, from before the v2 migration —
  # and an unbounded count folds them into "how is it going" forever.
  #
  # A window does not hide them: they are three days old and a 7d view still
  # shows them, correctly. What it buys is that the number stops being
  # cumulative, so a fixed problem eventually stops being reported as current.
  PERIODS = {
    "24h" => 24.hours,
    "7d"  => 7.days,
    "30d" => 30.days,
    "all" => nil
  }.freeze
  DEFAULT_PERIOD = "7d"

  def index
    @period = PERIODS.key?(params[:period]) ? params[:period] : DEFAULT_PERIOD
    @periods = PERIODS.keys

    @agent_logs  = audit_scope.order(occurred_at: :desc).limit(AUDIT_WINDOW).to_a
    @memories    = Agentkit::MemoryRecord.order(created_at: :desc).limit(MEMORY_WINDOW).to_a
    @suggestions = Agentkit::SuggestionRecord.order(created_at: :desc).limit(SUGGESTION_WINDOW).to_a
    @recommendations = TotalLookRecommendation.includes(:consumer, :garment, :skin_profile, :vto_result)
                                              .order(created_at: :desc).limit(20).to_a

    @stats = stats
  end

  private

  def since = PERIODS[@period]&.ago

  # `since` is a model scope, so the window is applied in SQL.
  def audit_scope
    since ? Agentkit::AuditRecord.since(since) : Agentkit::AuditRecord.all
  end

  # Counted in SQL rather than by loading the tables. Everything that can be
  # windowed is; memories and pending reviews are states rather than events, so
  # they stay absolute.
  def stats
    scope = audit_scope

    {
      total_invocations: scope.count,
      successful:        scope.where(status: "completed").count,
      # The model's own scope, so "error" counts as failed too.
      failed:            scope.merge(Agentkit::AuditRecord.failed).count,
      memories_stored:   Agentkit::Memory.count,
      pending_hitl:      Agentkit::SuggestionRecord.pending.count,
      # v2 prices input and output separately; the total is what this shows.
      tokens_used:       Agentkit::AuditRecord.total_tokens(scope),
      cost_usd:          Agentkit::AuditRecord.total_cost_usd(scope)
    }
  end
end
