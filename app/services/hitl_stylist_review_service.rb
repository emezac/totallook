# frozen_string_literal: true

# Thin wrapper kept for the controller and the existing specs.
#
# The block-passing dance is gone: in v2 what happens on approval is registered
# once in config/initializers/agentkit.rb via `Agentkit::HITL.on("stylist_review")`,
# so approving from the console, the engine's inbox at /agentkit, an A2A peer or
# this service all take the same path.
class HITLStylistReviewService
  def self.approve(suggestion_id, user: nil)
    Agentkit::HITL.approve(suggestion_id, actor: actor_for(user))
  end

  # An override is an *edited* approval. The kernel records the edit distance
  # between what the agent proposed and what the stylist actually shipped —
  # that difference is the training signal v0.1 was throwing away.
  def self.override(suggestion_id, new_garment:, user: nil, rationale: nil)
    suggestion = Agentkit::HITL.fetch!(suggestion_id)
    Agentkit::HITL.approve(
      suggestion_id,
      actor: actor_for(user),
      final_payload: suggestion.payload.merge(
        "override_sku"       => new_garment.sku,
        "override_rationale" => rationale || "Ajustado manualmente por el estilista."
      )
    )
  end

  # `code` must be one of Agentkit.config.hitl.rejection_codes — free text is no
  # longer accepted, because a prose reason cannot be aggregated into a finding.
  def self.reject(suggestion_id, user: nil, code: :not_valuable, reason: nil)
    suggestion = Agentkit::HITL.reject(suggestion_id, actor: actor_for(user), code: code, note: reason)
    recommendation = TotalLookRecommendation.find_by(id: suggestion.payload["recommendation_id"])
    recommendation&.update!(status: "rejected")
    suggestion
  end

  def self.actor_for(user)
    user ? "human:#{user.id}" : "human:console"
  end
end
