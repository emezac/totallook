# frozen_string_literal: true

class TotalLookCoordinatorAgent < ApplicationAgent
  class NoEligibleGarmentsError < StandardError; end

  # selfie_url is OPTIONAL. When it is blank, or when YouCam rejects the selfie
  # (face too small / angled / not forward-facing), the pipeline degrades
  # gracefully to a "fashion-only" path: it skips colour analysis and still
  # returns a garment recommendation + virtual try-on, which needs no face.
  def call(consumer:, body_photo_url:, selfie_url: nil, garment_pool: nil)
    # 1. Facial colour analysis (optional, non-fatal)
    skin_profile = diagnose_skin(consumer, selfie_url)

    # 2. Inclusive filtering (deterministic, no LLM)
    candidates = InclusivityGuardAgent.filter(garment_pool || account.garments, consumer)
    raise NoEligibleGarmentsError, "No eligible garments match measurements and adaptive criteria" if candidates.empty?

    # 3. Prior style memory for this brand
    precedents = recall_precedents(skin_profile, consumer)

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

  # Returns a SkinProfile, or nil when skin analysis is unavailable. A missing
  # selfie or a YouCam face-quality error must never abort a styling request —
  # fashion try-on does not need a face.
  def diagnose_skin(consumer, selfie_url)
    return nil if selfie_url.blank?

    SkinDiagnosticAgent.new(user: user, account: account).call(consumer, selfie_url: selfie_url)
  rescue YouCam::ApiError => e
    Rails.logger.warn("[TotalLookCoordinator] skin diagnosis unavailable (#{e.message}); continuing fashion-only")
    nil
  end

  def recall_precedents(skin_profile, consumer)
    query = ["style", skin_profile&.seasonal_palette, consumer.fit_preference].compact.join(" ")
    recall!(query, k: 5, types: ["insight", "pattern"])
  rescue StandardError => e
    Rails.logger.warn("[TotalLookCoordinator] recall failed (#{e.class}: #{e.message}); no precedents")
    []
  end

  def select_garment(skin_profile, candidates, consumer, precedents)
    palette = skin_profile&.seasonal_palette || "unspecified"
    ctx = build_context(query: "recommendation #{palette}")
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
    prompt =
      if skin_profile
        "In two sentences, explain why #{garment.name} flatters someone with a " \
        "#{skin_profile.undertone} undertone and a #{skin_profile.seasonal_palette} palette."
      else
        "In two sentences, explain why #{garment.name} (colour #{garment.primary_color_hex}) is a " \
        "versatile, flattering #{garment.category} choice that coordinates easily across looks."
      end
    chat(prompt, model: :fast).to_s
  rescue StandardError => e
    Rails.logger.warn("[TotalLookCoordinator] LLM rationale failed (#{e.class}: #{e.message}), using template rationale")
    if skin_profile
      "#{garment.name} complements the #{skin_profile.undertone} undertone with its " \
      "#{garment.primary_color_hex} colour, bringing out the consumer's " \
      "#{skin_profile.seasonal_palette} palette naturally and harmoniously."
    else
      "#{garment.name} is a versatile choice in #{garment.primary_color_hex}, flattering across a " \
      "wide range of complexions and easy to coordinate into a complete look."
    end
  end

  def selection_prompt(skin_profile, candidates, consumer, precedents)
    colour_line =
      if skin_profile
        "Colour profile: #{skin_profile.undertone} undertone, #{skin_profile.seasonal_palette} palette."
      else
        "Colour profile: not available (no facial analysis). Prefer a versatile, broadly flattering option."
      end

    <<~PROMPT
      #{colour_line}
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
