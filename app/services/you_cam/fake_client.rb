# frozen_string_literal: true

require_relative "client"
require_relative "color_theory"

module YouCam
  # Simulates the real API responses in development and test environments so
  # the flow can be exercised end to end without spending YouCam credits.
  #
  # It mimics the real contract rather than shortcutting it: it emits measured
  # hex colours the way the Facial Color Tones Analyzer does, then runs them
  # through the same ColorTheory interpretation as RealClient. So the undertone
  # and palette seen in fake mode are computed, not invented.
  class FakeClient < Client
    # Representative measured skin tones spanning the ITA range, from very
    # light cool to deep warm.
    SKIN_TONES = %w[#f4d9c8 #e8b98f #d9a679 #b9947c #a4713f #7a4a2b #4d2f1c].freeze
    EYE_COLORS = { "#293F9B" => "Blue", "#5B3A29" => "Brown", "#3F6B4A" => "Green", "#7A7A7A" => "Gray" }.freeze
    HAIR_COLORS = { "#1c1c1c" => "Black", "#5B2B31" => "Auburn", "#a0805a" => "Brown", "#d8c08a" => "Blonde" }.freeze

    def facial_color_tones(image_url:, strictness: nil)
      skin_hex = SKIN_TONES.sample
      eye_hex, eye_name   = EYE_COLORS.to_a.sample
      hair_hex, hair_name = HAIR_COLORS.to_a.sample

      ColorTheory.profile(skin_hex).merge(
        "skin_color"      => skin_hex,
        "eye_color"       => eye_hex,
        "eye_color_name"  => eye_name,
        "hair_color"      => hair_hex,
        "hair_color_name" => hair_name,
        "lip_color"       => "#D23245",
        "eyebrow_color"   => "#5B2B31"
      )
    end

    def try_on(category:, person_image_url:, garment_image_url:, gender: nil)
      cfg = YouCam.vto_config(category)
      {
        "try_on_image_url" => "https://fake.youcam.local/vto/#{cfg[:category]}/#{SecureRandom.hex(6)}.jpg",
        "fit_confidence"   => rand(0.55..0.98).round(2),
        "category"         => cfg[:category]
      }
    end

    def apparel_vto(person_image_url:, garment_image_url:)
      try_on(category: "cloth", person_image_url: person_image_url, garment_image_url: garment_image_url)
    end

    def skin_analysis(image_url:)
      # Two scales, as the engine returns them — and ui_score sits ABOVE
      # raw_score, because the vendor calibrates it upward on purpose. A fake
      # that returned one number would let a spec pass while the real client
      # decided on a different scale entirely.
      raw_scores = RealClient::SKIN_ACTIONS.to_h { |action| [action, rand(30.0..95.0).round(2)] }
      ui_scores  = raw_scores.transform_values { |raw| [(raw * 0.75 + 30).round, 100].min }

      {
        "concerns"   => raw_scores.select { |_a, raw| raw < RealClient::SKIN_CONCERN_THRESHOLD }.keys,
        "scores"     => ui_scores,
        "raw_scores" => raw_scores
      }
    end
  end
end
