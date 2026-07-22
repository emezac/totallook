# frozen_string_literal: true

module YouCam
  # The YouCam Facial Color Tones Analyzer returns measured colours as hex
  # values (skin, eye, eyebrow, lip, hair). It does NOT return an undertone or
  # a seasonal palette - those are interpretations, and deriving them is our
  # job.
  #
  # We do it with the colour science the cosmetics industry actually uses
  # rather than with a lookup table:
  #
  #   sRGB -> linear RGB -> CIE XYZ (D65) -> CIE L*a*b*
  #
  #   * ITA (Individual Typology Angle) = atan((L* - 50) / b*) classifies skin
  #     depth. It is the standard measure in dermatology and cosmetic science.
  #   * Hue angle h_ab = atan(b* / a*) separates golden/yellow skin (warm) from
  #     pink/blue skin (cool), because a* is the red-green axis and b* is the
  #     yellow-blue one.
  #
  # Undertone and depth together select one of the four seasonal palettes that
  # drive garment colour matching downstream.
  module ColorTheory
    module_function

    # --- public API ---------------------------------------------------------

    # Full interpretation of a measured skin hex.
    def profile(skin_hex)
      lab = lab(skin_hex)
      return {} if lab.nil?

      ita  = ita_degrees(lab)
      hue  = hue_angle_degrees(lab)
      tone = undertone(hue)

      {
        "undertone"        => tone,
        "seasonal_palette" => seasonal_palette(tone, ita),
        "depth"            => depth(ita),
        "ita_degrees"      => ita.round(2),
        "hue_angle"        => hue.round(2),
        "lab"              => { "l" => lab[0].round(2), "a" => lab[1].round(2), "b" => lab[2].round(2) }
      }
    end

    # Warm skin carries more yellow relative to red (higher hue angle);
    # cool skin is pinker (lower hue angle).
    def undertone(hue_angle)
      case hue_angle
      when 60..Float::INFINITY then "warm"
      when 50...60             then "neutral"
      else                          "cool"
      end
    end

    # ITA decreases as skin gets deeper. Thresholds follow the usual
    # very light / light / intermediate / tan / brown / dark banding.
    def depth(ita)
      case ita
      when 55..Float::INFINITY then "very_light"
      when 41...55             then "light"
      when 28...41             then "intermediate"
      when 10...28             then "tan"
      when -30...10            then "brown"
      else                          "deep"
      end
    end

    # The four palettes match the values the FakeClient produces, so both
    # clients feed the UI and the LLM prompt identical vocabulary.
    def seasonal_palette(undertone, ita)
      light = ita >= 41

      case undertone
      when "warm"    then light ? "Light Spring" : "Warm Autumn"
      when "cool"    then light ? "Soft Summer"  : "Cool Winter"
      else                light ? "Soft Summer"  : "Warm Autumn"
      end
    end

    # --- colour space conversion -------------------------------------------

    # CIE L*a*b* under a D65 illuminant, the reference white for sRGB.
    def lab(hex)
      rgb = rgb(hex)
      return nil if rgb.nil?

      x, y, z = xyz(rgb)

      # D65 reference white
      fx = pivot(x / 95.047)
      fy = pivot(y / 100.000)
      fz = pivot(z / 108.883)

      [
        (116 * fy) - 16,
        500 * (fx - fy),
        200 * (fy - fz)
      ]
    end

    def ita_degrees(lab)
      l, _a, b = lab
      return 0.0 if b.zero?

      Math.atan((l - 50) / b) * 180 / Math::PI
    end

    def hue_angle_degrees(lab)
      _l, a, b = lab
      return 0.0 if a.zero? && b.zero?

      degrees = Math.atan2(b, a) * 180 / Math::PI
      degrees.negative? ? degrees + 360 : degrees
    end

    def rgb(hex)
      match = hex.to_s.strip.delete_prefix("#")
      return nil unless match.match?(/\A[0-9a-fA-F]{6}\z/)

      [match[0, 2], match[2, 2], match[4, 2]].map { |pair| pair.to_i(16) }
    end

    def xyz(rgb)
      r, g, b = rgb.map { |channel| linearize(channel / 255.0) * 100 }

      [
        (r * 0.4124) + (g * 0.3576) + (b * 0.1805),
        (r * 0.2126) + (g * 0.7152) + (b * 0.0722),
        (r * 0.0193) + (g * 0.1192) + (b * 0.9505)
      ]
    end

    # Undo the sRGB transfer function.
    def linearize(channel)
      channel > 0.04045 ? (((channel + 0.055) / 1.055)**2.4) : (channel / 12.92)
    end

    def pivot(value)
      value > 0.008856 ? Math.cbrt(value) : ((7.787 * value) + (16.0 / 116))
    end
  end
end
