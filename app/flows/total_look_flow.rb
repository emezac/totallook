# frozen_string_literal: true

# The Total Look pipeline as a declared graph.
#
# v0.1 expressed this as six imperative steps inside TotalLookCoordinatorAgent,
# each wrapped in its own `rescue StandardError` so a non-essential failure
# would not abort the request. The graceful degradation was correct but
# invisible: nothing recorded which step degraded, how often, or how long it
# took. Here `on_error: :continue` makes tolerance a property of the node — the
# failure is still recorded on the step and in telemetry, just not fatal.
class TotalLookFlow < Agentkit::Flow
  class NoEligibleGarmentsError < StandardError; end

  input :consumer, :body_photo_url, :selfie_url, :garment_pool, :skin_capture

  # 1. Facial colour analysis. Optional: a missing or rejected selfie must never
  #    abort a styling request, because virtual try-on does not need a face.
  step :diagnose_skin, on_error: :continue do |ctx|
    capture = ctx.input[:skin_capture]
    selfie  = ctx.input[:selfie_url] || capture&.analysable
    next nil if selfie.blank?

    SkinDiagnosticAgent.new(context: ctx.context)
                       .call(ctx.input[:consumer], selfie_url: selfie, capture: capture)
  end

  # 2. Inclusive filtering — deterministic, no LLM. This one IS essential.
  step :filter_candidates do |ctx|
    pool = ctx.input[:garment_pool] || ctx.context.account.garments
    eligible = InclusivityGuardAgent.filter(pool, ctx.input[:consumer])
    raise NoEligibleGarmentsError, "No eligible garments match measurements and adaptive criteria" if eligible.empty?

    eligible
  end

  # 3. Prior style memory for this brand. Keyword mode by default (see the
  #    initializer): useful recall, zero embedding calls per request.
  step :recall_precedents, on_error: :continue do |ctx|
    skin  = ctx[:diagnose_skin].value
    query = ["style", skin&.seasonal_palette, ctx.input[:consumer].fit_preference].compact.join(" ")
    Agentkit::Memory.recall(query, k: 5, types: %w[insight pattern], context: ctx.context)
  end

  step :select_garment, agent: GarmentSelectionAgent,
                        input: ->(ctx) {
                          { skin_profile: ctx[:diagnose_skin].value,
                            candidates:   ctx[:filter_candidates].value,
                            consumer:     ctx.input[:consumer],
                            precedents:   ctx[:recall_precedents].value || [] }
                        }

  # 5. Virtual try-on. Essential: without it there is no recommendation.
  step :try_on do |ctx|
    StylingVTOAgent.new(context: ctx.context).call(
      ctx.input[:consumer], ctx[:select_garment].value,
      body_photo_url: ctx.input[:body_photo_url]
    )
  end

  step :rationale, agent: RationaleAgent,
                   input: ->(ctx) {
                     { garment: ctx[:select_garment].value, skin_profile: ctx[:diagnose_skin].value }
                   }

  step :persist do |ctx|
    TotalLookRecommendation.create!(
      account:      ctx.context.account,
      consumer:     ctx.input[:consumer],
      garment:      ctx[:select_garment].value,
      skin_profile: ctx[:diagnose_skin].value,
      vto_result:   ctx[:try_on].value,
      rationale:    ctx[:rationale].value,
      status:       "delivered"
    )
  end

  # 8. Escalate low-confidence or luxury fits to a human stylist. The suggestion
  #    carries the recommendation id so the HITL handler in the initializer can
  #    apply the decision — v0.1 needed a service class with a block for this.
  step :escalate, if: ->(ctx) { escalate?(ctx) } do |ctx|
    recommendation = ctx[:persist].value
    vto            = ctx[:try_on].value

    Agentkit::HITL.suggest!(
      type: "stylist_review",
      title: "Stylist review: #{recommendation.consumer.external_ref}",
      description: recommendation.rationale,
      priority: vto.fit_confidence.to_f < 0.6 ? "high" : "medium",
      source_agent: "TotalLookFlow",
      suggestable: recommendation,
      idempotency_key: "stylist_review:#{recommendation.id}",
      payload: { "recommendation_id" => recommendation.id,
                 "fit_confidence" => vto.fit_confidence,
                 "sku" => recommendation.garment.sku },
      context: ctx.context
    )
    recommendation.update!(status: "pending_hitl")
    recommendation
  end

  def self.escalate?(ctx)
    vto = ctx[:try_on].value
    return false if vto.nil?

    vto.fit_confidence.to_f < 0.8 ||
      ctx[:select_garment].value.category == "outerwear_luxury"
  end
end
