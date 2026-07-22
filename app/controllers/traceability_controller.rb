# frozen_string_literal: true

class TraceabilityController < ApplicationController
  def index
    @agent_logs  = Agentkit::AgentLog.order(created_at: :desc).limit(50).to_a
    @memories    = Agentkit::Memory.order(created_at: :desc).limit(30).to_a
    @suggestions = Agentkit::AgentSuggestion.order(created_at: :desc).limit(20).to_a
    @recommendations = TotalLookRecommendation.includes(:consumer, :garment, :skin_profile, :vto_result)
                                              .order(created_at: :desc).limit(20).to_a

    # Stats are global, not scoped to the 50-row window shown below.
    @stats = {
      total_invocations: Agentkit::AgentLog.count,
      successful:        Agentkit::AgentLog.where(status: "completed").count,
      failed:            Agentkit::AgentLog.where(status: "failed").count,
      memories_stored:   Agentkit::Memory.count,
      pending_hitl:      Agentkit::AgentSuggestion.where(status: "pending").count,
      tokens_used:       Agentkit::AgentLog.sum(:tokens_used),
      cost_usd:          Agentkit::AgentLog.sum(:cost_usd)
    }
  end
end
