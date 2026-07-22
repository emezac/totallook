# frozen_string_literal: true

class TotalLookCoordinatorAgent < ApplicationAgent
  class NoEligibleGarmentsError < StandardError; end

  def call(consumer:, selfie_url:, body_photo_url:, garment_pool: nil)
    # 1. Facial colour analysis
    skin_profile = SkinDiagnosticAgent.new(user: user, account: account).call(consumer, selfie_url: selfie_url)

    # 2. Inclusive filtering (deterministic, no LLM)
    candidates = InclusivityGuardAgent.filter(garment_pool || account.garments, consumer)
    raise NoEligibleGarmentsError, "No eligible garments match measurements and adaptive criteria" if candidates.empty?

    # 3. Prior style memory for this brand
    precedents = recall!("style #{skin_profile.seasonal_palette} #{consumer.fit_preference}", k: 5, types: ["insight", "pattern"])

    # 4. LLM reasoning: pick the ideal garment (with deterministic fallback)
    garment = select_garment(skin_profile, candidates, consumer, precedents)

    # 5. Virtual try-on for the chosen garment
    vto = StylingVTOAgent.new(user: user, account: account).call(consumer, garment, body_photo_url: body_photo_url)

    # 6. Natural-language rationale (with fallback)
    rationale = build_rationale(garment, skin_profile)

    recommendation = TotalLookRecommendation.create!(
      account: account,
      consumer: consumer,
      garment: garment,
      skin_profile: skin_profile,
      vto_result: vto,
      rationale: rationale,
      status: "delivered"
    )

    maybe_escalate_to_hitl(recommendation, vto)

    recommendation
  end

  private

  def select_garment(skin_profile, candidates, consumer, precedents)
    ctx = build_context(query: "recommendation #{skin_profile.seasonal_palette}")
    raw_response = chat(
      selection_prompt(skin_profile, candidates, consumer, precedents),
      model: :default,
      system: ctx
    )
    chosen_sku = raw_response.to_s.strip
    candidates.find { |g| g.sku == chosen_sku } || candidates.first
  rescue StandardError => e
    Rails.logger.warn("[TotalLookCoordinator] LLM selection failed (#{e.class}: #{e.message}), using deterministic fallback")
    candidates.first
  end

  def build_rationale(garment, skin_profile)
    chat(
      "In two sentences, explain why #{garment.name} flatters someone with a " \
      "#{skin_profile.undertone} undertone and a #{skin_profile.seasonal_palette} palette.",
      model: :fast
    ).to_s
  rescue StandardError => e
    Rails.logger.warn("[TotalLookCoordinator] LLM rationale failed (#{e.class}: #{e.message}), using template rationale")
    "#{garment.name} complements the #{skin_profile.undertone} undertone with its " \
    "#{garment.primary_color_hex} colour, bringing out the consumer's " \
    "#{skin_profile.seasonal_palette} palette naturally and harmoniously."
  end

  def selection_prompt(skin_profile, candidates, consumer, precedents)
    <<~PROMPT
      Colour profile: #{skin_profile.undertone} undertone, #{skin_profile.seasonal_palette} palette.
      Fit preference: #{consumer.fit_preference}.
      Relevant style precedents: #{precedents.map(&:content).join(' | ')}
      Eligible catalog (SKU: colour): #{candidates.map { |g| "#{g.sku}:#{g.primary_color_hex}" }.join(', ')}

      Reply with the SKU of the most suitable garment AND NOTHING ELSE.
    PROMPT
  end

  def maybe_escalate_to_hitl(recommendation, vto)
    return unless vto.fit_confidence < 0.8 || recommendation.garment.category == "outerwear_luxury"

    suggest!(
      type: "stylist_review",
      title: "Stylist review: #{recommendation.consumer.external_ref}",
      description: recommendation.rationale,
      priority: vto.fit_confidence < 0.6 ? "high" : "medium",
      suggestable: recommendation,
      payload: { "fit_confidence" => vto.fit_confidence, "sku" => recommendation.garment.sku }
    )
    recommendation.update!(status: "pending_hitl")
  end
end
