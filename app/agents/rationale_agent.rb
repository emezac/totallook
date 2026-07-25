# frozen_string_literal: true

# Writes the two-sentence explanation shown to the consumer. Uses the cheap
# profile and always degrades to a template — a styling response must never fail
# because the copywriting call did.
class RationaleAgent < ApplicationAgent
  prompt_id :styling_rationale

  def call(input)
    garment = input[:garment]
    skin    = input[:skin_profile]

    chat(prompt_for(garment, skin), model: :fast).to_s.presence || template(garment, skin)
  rescue Agentkit::LLMError => e
    Rails.logger.warn("[Rationale] template fallback: #{e.class}")
    template(garment, skin)
  end

  private

  def prompt_for(garment, skin)
    if skin
      "In two sentences, explain why #{garment.name} flatters someone with a " \
        "#{skin.undertone} undertone and a #{skin.seasonal_palette} palette."
    else
      "In two sentences, explain why #{garment.name} (colour #{garment.primary_color_hex}) is a " \
        "versatile, flattering #{garment.category} choice that coordinates easily across looks."
    end
  end

  def template(garment, skin)
    if skin
      "#{garment.name} complements the #{skin.undertone} undertone with its " \
        "#{garment.primary_color_hex} colour, bringing out the consumer's " \
        "#{skin.seasonal_palette} palette naturally and harmoniously."
    else
      "#{garment.name} is a versatile choice in #{garment.primary_color_hex}, flattering across a " \
        "wide range of complexions and easy to coordinate into a complete look."
    end
  end
end
