# frozen_string_literal: true

class HITLStylistReviewService
  def self.approve(suggestion_id, user:)
    Agentkit::HITLEngine.approve(suggestion_id, user: user) do |suggestion|
      rec = suggestion.suggestable
      rec.update!(status: "delivered") if rec.respond_to?(:update!)
    end
  end

  def self.override(suggestion_id, new_garment:, user:, rationale: nil)
    Agentkit::HITLEngine.approve(suggestion_id, user: user) do |suggestion|
      rec = suggestion.suggestable
      if rec.respond_to?(:update!)
        rec.update!(
          garment: new_garment,
          rationale: rationale || "Ajustado manualmente por el estilista.",
          status: "delivered_overridden"
        )
      end
    end
  end

  def self.reject(suggestion_id, user:, reason: nil)
    suggestion = Agentkit::HITLEngine.reject(suggestion_id, user: user, reason: reason)
    rec = suggestion.suggestable
    rec.update!(status: "rejected") if rec.respond_to?(:update!)
    suggestion
  end
end
