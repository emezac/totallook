# frozen_string_literal: true

# Auditable colour ranking for garments.
#
# Personal-colour seasons are a styling framework, not a medical diagnosis.
# Within that framework, however, the comparison should be reproducible: each
# season has a documented reference palette and garments are ranked by CIE76
# distance in L*a*b*, rather than asking an LLM to eyeball hexadecimal strings.
class GarmentColorMatcher
  VERSION = "cie76-seasonal-v1"

  PALETTE_ANCHORS = {
    "Light Spring" => {
      "#E8DDC7" => "warm ivory",
      "#C8A46B" => "camel",
      "#55705A" => "fresh olive",
      "#496A78" => "warm teal"
    },
    "Warm Autumn" => {
      "#3A261F" => "espresso",
      "#59452F" => "deep camel",
      "#3D4A37" => "forest olive",
      "#704133" => "warm auburn"
    },
    "Soft Summer" => {
      "#596675" => "slate blue",
      "#7D8288" => "dove grey",
      "#5C5362" => "soft plum",
      "#465463" => "muted navy"
    },
    "Cool Winter" => {
      "#111214" => "obsidian black",
      "#17233D" => "midnight navy",
      "#3A3D42" => "graphite",
      "#F1F3F5" => "optic white"
    }
  }.freeze

  def self.rank(garments, skin_profile)
    new(skin_profile).rank(garments)
  end

  def initialize(skin_profile)
    @skin_profile = skin_profile
  end

  def rank(garments)
    Array(garments).filter_map do |garment|
      evidence = evidence_for(garment)
      evidence.merge(garment: garment) if evidence
    end.sort_by { |entry| -entry[:score] }
  end

  def evidence_for(garment)
    palette = canonical_palette(@skin_profile&.seasonal_palette)
    garment_lab = YouCam::ColorTheory.lab(garment&.primary_color_hex)
    return nil if palette.nil? || garment_lab.nil?

    nearest_hex, nearest_name, distance = nearest_anchor(garment_lab, palette)
    score = [[100.0 - (distance * 2.0), 0.0].max, 100.0].min.round(1)

    {
      score: score,
      palette: palette,
      undertone: @skin_profile.undertone,
      garment_hex: garment.primary_color_hex,
      reference_hex: nearest_hex,
      reference_name: nearest_name,
      delta_e: distance.round(2),
      method: VERSION,
      explanation: "#{garment.primary_color_hex} is closest to #{nearest_name} " \
                   "(#{nearest_hex}) in the #{palette} formalwear palette."
    }
  end

  private

  def canonical_palette(value)
    text = value.to_s.downcase
    PALETTE_ANCHORS.keys.find { |name| text.include?(name.downcase) } ||
      case text
      when /spring/ then "Light Spring"
      when /autumn|fall/ then "Warm Autumn"
      when /summer/ then "Soft Summer"
      when /winter/ then "Cool Winter"
      end
  end

  def nearest_anchor(garment_lab, palette)
    PALETTE_ANCHORS.fetch(palette).map do |hex, name|
      [hex, name, delta_e(garment_lab, YouCam::ColorTheory.lab(hex))]
    end.min_by(&:last)
  end

  def delta_e(first, second)
    Math.sqrt(first.zip(second).sum { |a, b| (a - b)**2 })
  end
end
