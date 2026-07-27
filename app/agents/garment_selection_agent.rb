# frozen_string_literal: true

# Picks the garment. Extracted from TotalLookCoordinatorAgent so the LLM step is
# independently testable, versionable and measurable.
#
# v0.1 asked the model to "Reply with the SKU AND NOTHING ELSE" and then did
# `raw_response.to_s.strip`, falling back to `candidates.first` whenever the
# model added a word of prose. The schema makes the contract explicit and the
# kernel re-asks once on a violation before giving up.
class GarmentSelectionAgent < ApplicationAgent
  prompt_id :garment_selection

  SCHEMA = Agentkit::LLM::Schema.define do
    string :sku,    required: true, min_length: 3
    string :reason, required: true, min_length: 10
    number :confidence, min: 0, max: 1
  end

  # @param input [Hash] :skin_profile, :candidates, :consumer, :precedents
  def call(input)
    candidates = input[:candidates]
    ranking = GarmentColorMatcher.rank(candidates, input[:skin_profile])
    parsed = chat(selection_prompt(input), model: :default, schema: SCHEMA)

    chosen = candidates.find { |g| g.sku == parsed[:sku] }
    return enforce_colour_floor(chosen, ranking) if chosen

    # The model named a SKU that is not in the eligible set — that is a
    # selection failure, not a formatting one.
    Agentkit::Telemetry.emit("totallook.selection.off_catalog",
                             dims: { sku: parsed[:sku] }, measures: { count: 1 })
    ranking.first&.fetch(:garment) || candidates.first
  rescue Agentkit::SchemaViolation, Agentkit::LLMError => e
    Rails.logger.warn("[GarmentSelection] falling back to deterministic pick: #{e.class}")
    Agentkit::Telemetry.emit("totallook.selection.fallback",
                             dims: { error_class: e.class.name }, measures: { count: 1 })
    ranking&.first&.fetch(:garment) || candidates.first
  end

  private

  def selection_prompt(input)
    skin       = input[:skin_profile]
    candidates = input[:candidates]
    ranking    = GarmentColorMatcher.rank(candidates, skin)
    score_line = ranking.map { |entry| "#{entry[:garment].sku}=#{entry[:score]}/100" }.join(", ")
    colour_line =
      if skin
        "Colour profile: #{skin.undertone} undertone, #{skin.seasonal_palette} palette."
      else
        "Colour profile: not available (no facial analysis). Prefer a versatile, broadly flattering option."
      end

    <<~PROMPT
      #{colour_line}
      Fit preference: #{input[:consumer].fit_preference}.
      Relevant style precedents: #{Array(input[:precedents]).map(&:content).join(' | ')}
      Eligible catalog (SKU: colour): #{candidates.map { |g| "#{g.sku}:#{g.primary_color_hex}" }.join(', ')}
      Deterministic CIE76 seasonal-colour scores: #{score_line.presence || "not available"}.

      Choose the most suitable garment from the eligible catalog only. Treat the
      colour score as the primary constraint; use style context only to break close ties.
    PROMPT
  end

  # The LLM may break a near-tie for style, but it cannot replace a materially
  # stronger measured colour match with a weaker one.
  def enforce_colour_floor(chosen, ranking)
    return chosen if ranking.blank?

    best = ranking.first
    chosen_entry = ranking.find { |entry| entry[:garment] == chosen }
    return best[:garment] if chosen_entry.nil?
    return chosen if chosen_entry[:score] >= best[:score] - 5.0

    Agentkit::Telemetry.emit(
      "totallook.selection.colour_override",
      dims: { llm_sku: chosen.sku, selected_sku: best[:garment].sku },
      measures: { score_gap: best[:score] - chosen_entry[:score] }
    )
    best[:garment]
  end
end
