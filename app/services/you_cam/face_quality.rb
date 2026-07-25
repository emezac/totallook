# frozen_string_literal: true

module YouCam
  # Face-quality policy.
  #
  # The two engines this app calls publish DIFFERENT error codes, and getting
  # that wrong has bitten twice already: first by inventing codes, then by
  # adopting the Skin Analysis family for a client that mostly talks to Facial
  # Color Tones. Both families are handled here, and `retryable?` reflects what
  # each engine can actually be asked to reconsider.
  #
  #   skin-tone-analysis  (AI Facial Color Tones Analyzer) — undertone, palette.
  #     This is the one the styling pipeline depends on. It publishes angle and
  #     forward-facing codes, which is exactly what face_angle_strictness_level
  #     governs, so the strictness ladder has real work to do here.
  #
  #   skin-analysis       (AI Skin Analysis) — concerns, used for skin_concerns.
  #     Its codes are prefixed error_src_ and describe the photo itself; no
  #     amount of loosening rescues them.
  #
  # Three layers of defence, cheapest first: capture time (the Camera Kit),
  # analysis time (the strictness ladder), and the fashion-only fallback.
  module FaceQuality
    STRICTNESS_LEVELS = %w[strict high medium low flexible].freeze
    DEFAULT_STRICTNESS = "high"

    # Both engines agree on this one: "el rostro debe ocupar más del 60% del
    # ancho de la imagen".
    MIN_FACE_WIDTH_RATIO = 0.60

    # Per-feature frame rules. They genuinely differ — Facial Color Tones
    # accepts far smaller images than Skin Analysis, and only takes JPEG.
    SPECS = {
      "skin-tone-analysis" => { min_side: 320,  max_long_side: 4096,
                                formats: %w[image/jpeg image/jpg] },
      "skin-analysis"      => { min_side: 480,  max_long_side: 4096,
                                formats: %w[image/jpeg image/jpg image/png] },
      "skin-analysis-hd"   => { min_side: 1080, max_long_side: 4096,
                                formats: %w[image/jpeg image/jpg image/png] }
    }.freeze
    DEFAULT_FEATURE = "skin-tone-analysis"

    # Documented codes. Matched on the code itself so a change in the
    # surrounding message text cannot silently break classification.
    #
    # The angle family is the reason the strictness ladder exists: those are the
    # rejections face_angle_strictness_level relaxes.
    TONE_CODES = {
      "error_face_angle"             => :face_angle,   # _upward, _downward, _leftward…
      "error_face_not_forward_facing" => :not_forward_facing,
      "error_face_position_invalid"  => :face_position_invalid,
      "error_face_position_too_small" => :face_too_small,
      "error_below_min_image_size"   => :image_too_small
    }.freeze

    SKIN_ANALYSIS_CODES = {
      "error_src_face_too_small"    => :face_too_small,
      "error_src_face_out_of_bound" => :face_out_of_bound,
      "error_lighting_dark"         => :lighting_dark,
      "error_exceed_max_image_size" => :image_too_large
    }.freeze

    # Longest first, so error_face_position_too_small is not shadowed by
    # error_face_position_invalid's shorter prefix.
    ERROR_CODES = TONE_CODES.merge(SKIN_ANALYSIS_CODES)
                            .sort_by { |code, _| -code.length }.to_h.freeze

    # What a looser face_angle_strictness_level can plausibly rescue: the
    # orientation of the head. Nothing else — a face filling too little of the
    # frame is still too small at `flexible`.
    RETRYABLE = %i[face_angle not_forward_facing face_position_invalid].freeze

    GUIDANCE = {
      face_angle:            "Mirá de frente a la cámara, sin inclinar ni girar la cabeza.",
      not_forward_facing:    "Mirá directamente a la cámara.",
      face_position_invalid: "Centrá el rostro y que se vea completo, de frente.",
      face_too_small:        "Acercate: el rostro debe ocupar más del 60% del ancho de la foto.",
      face_out_of_bound:     "Centrá el rostro; parte de la cara queda fuera del encuadre.",
      lighting_dark:         "Buscá un ambiente bien iluminado, con luz pareja y sin contraluz.",
      image_too_small:       "La foto tiene poca resolución. Usá la cámara en calidad alta.",
      image_too_large:       "La foto excede el tamaño admitido.",
      unsupported_format:    "El análisis de tono sólo acepta JPG.",
      multiple_faces:        "Sólo una persona por foto.",
      no_face:               "No detectamos un rostro en la imagen.",
      eyes_closed:           "Mantené los ojos abiertos y mirando a la cámara."
    }.freeze

    # The vendor's own shooting advice, worth showing before the photo rather
    # than after the rejection.
    SHOOTING_TIPS = [
      "Sacate los anteojos.",
      "Despejá la frente: el flequillo no debe taparla.",
      "Sin maquillaje, para un resultado más preciso.",
      "Boca cerrada, ojos abiertos, expresión neutra.",
      "Una sola persona en la foto.",
      "Preferí orientación vertical antes que horizontal."
    ].freeze

    # What the Camera Kit reports at capture time, in the same vocabulary.
    # Read from the shipped SDK bundle: the checker emits
    # { hasFace, area, frontal, lighting, nakedeye, faceangle }.
    SDK_VERDICTS = {
      "area"      => { "toosmall" => :face_too_small,
                       "outofboundary" => :face_position_invalid,
                       "notgood" => :face_position_invalid },
      "frontal"   => { "notgood" => :not_forward_facing },
      "faceangle" => { "notgood" => :face_angle },
      "lighting"  => { "notgood" => :lighting_dark },
      "nakedeye"  => { "notgood" => :eyes_closed }
    }.freeze

    module_function

    # @return [Symbol, nil] a stable reason code, or nil when the failure is not
    #   about the face — a timeout, an auth error, unknown_internal_error.
    def classify(message)
      text = message.to_s.downcase
      ERROR_CODES.each { |code, reason| return reason if text.include?(code) }

      nil
    end

    def retryable?(reason) = RETRYABLE.include?(reason)
    def guidance_for(reason) = GUIDANCE[reason]

    def spec_for(feature) = SPECS.fetch(feature.to_s, SPECS.fetch(DEFAULT_FEATURE))

    def format_supported?(content_type, feature: DEFAULT_FEATURE)
      spec_for(feature)[:formats].include?(content_type.to_s.downcase)
    end

    # Checks a frame against the documented rules before a unit is spent on it.
    def frame_acceptable?(width:, height:, face_width: nil, feature: DEFAULT_FEATURE)
      spec = spec_for(feature)
      return false if [width, height].min < spec[:min_side]
      return false if [width, height].max > spec[:max_long_side]
      return true if face_width.nil?

      (face_width.to_f / width) > MIN_FACE_WIDTH_RATIO
    end

    def issues_from_checks(checks)
      checks = (checks || {}).transform_keys(&:to_s)
      return [:no_face] if checks["hasFace"] == false

      SDK_VERDICTS.filter_map { |dimension, verdicts| verdicts[checks[dimension].to_s] }.uniq
    end

    # True when capture time and analysis time disagree: the Kit released the
    # photo, the engine then refused it.
    def mismatch?(checks, engine_reason)
      return false if engine_reason.nil?

      issues_from_checks(checks).empty?
    end

    def ladder(from: DEFAULT_STRICTNESS, floor: nil)
      from  = normalize(from)
      floor = floor.nil? ? from : normalize(floor)

      start_i = STRICTNESS_LEVELS.index(from)
      end_i   = STRICTNESS_LEVELS.index(floor)
      return [from] if end_i < start_i

      STRICTNESS_LEVELS[start_i..end_i]
    end

    def normalize(level)
      value = level.to_s.downcase
      STRICTNESS_LEVELS.include?(value) ? value : DEFAULT_STRICTNESS
    end

    def configured_ladder
      ladder(from: ENV.fetch("SKIN_TONE_STRICTNESS", DEFAULT_STRICTNESS),
             floor: ENV["SKIN_TONE_STRICTNESS_FLOOR"])
    end
  end
end
