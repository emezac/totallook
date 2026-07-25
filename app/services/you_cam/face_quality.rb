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
    # ancho de la imagen". Skin Analysis also names a comfortable ceiling —
    # "approximately 60–80% of the image width" — which is guidance rather than
    # a documented rejection, so it warns instead of refusing.
    MIN_FACE_WIDTH_RATIO = 0.60
    IDEAL_FACE_WIDTH_RANGE = (0.60..0.80)

    # Per-feature frame rules. They genuinely differ, and not only in the
    # minimum: only the tone engine caps the long side. Skin Analysis has no
    # long-side limit at all — anything over 2560 is resized server-side — so
    # rejecting a tall image locally would refuse a photo the API accepts.
    SPECS = {
      # "long side <= 4096, single person only… jpg/jpeg… < 10MB".
      "skin-tone-analysis" => { min_side: 320,  max_long_side: 4096,
                                formats: %w[image/jpeg image/jpg],
                                max_bytes: 10 * 1024 * 1024, single_person: true },
      # "Minimum short side 480. There is no limit on the long side; however,
      # if it exceeds 2560 pixels, the system will automatically resize it."
      "skin-analysis"      => { min_side: 480,  max_long_side: nil,
                                formats: %w[image/jpeg image/jpg image/png],
                                max_bytes: 10 * 1024 * 1024 },
      "skin-analysis-hd"   => { min_side: 1080, max_long_side: nil,
                                formats: %w[image/jpeg image/jpg image/png],
                                max_bytes: 10 * 1024 * 1024 },
      # Virtual try-on, as documented for the 2D bracelet endpoint: "long side
      # <= 4096, < 10MB, jpg/jpeg/png". No minimum is published.
      "2d-vto/bracelet"    => { min_side: 0, max_long_side: 4096,
                                formats: %w[image/jpeg image/jpg image/png],
                                max_bytes: 10 * 1024 * 1024 },
      # Clothes try-on. The specs table recommends 512x384 and the engine
      # REJECTS below a 128px long side — two different numbers, and only the
      # second is a rejection. Enforcing the recommendation would refuse images
      # the API accepts, which is the mistake the 4096 ceiling already was.
      "cloth-v3"           => { min_side: 0, min_long_side: 128, max_long_side: 4096,
                                formats: %w[image/jpeg image/jpg image/png],
                                max_bytes: 10 * 1024 * 1024,
                                recommended: "1024x768" }
    }.freeze
    DEFAULT_FEATURE = "skin-tone-analysis"

    # A feature we have no published rules for. Deliberately permissive: the
    # previous fallback handed unknown features the TONE spec, which is the
    # narrowest of the lot (jpg only). cloth-v3 accepts PNG, so a garment image
    # would have been refused locally by a rule that was never its own.
    #
    # It has not bitten yet only because try_on passes src_file_url straight
    # through instead of uploading. Guessing strictly on someone else's
    # behalf is how it would.
    UNKNOWN_SPEC = { min_side: 0, max_long_side: nil, formats: nil }.freeze

    # The eleven documented codes, each kept distinct.
    #
    # The six angle codes deserve their own reasons rather than one bucket: the
    # engine has already worked out WHICH WAY the head is turned, and says so
    # ("angled too far upward — slightly tilt head down"). Collapsing them into
    # a generic :face_angle throws away the one thing that lets us tell a
    # shopper what to change instead of "try again".
    TONE_CODES = {
      "error_face_angle_upward"     => :face_angle_upward,
      "error_face_angle_downward"   => :face_angle_downward,
      "error_face_angle_leftward"   => :face_angle_leftward,
      "error_face_angle_rightward"  => :face_angle_rightward,
      "error_face_angle_left_tilt"  => :face_tilt_left,
      "error_face_angle_right_tilt" => :face_tilt_right,
      "error_face_not_forward_facing"       => :not_forward_facing,
      "error_face_position_out_of_boundary" => :face_out_of_bound,
      "error_face_position_invalid"         => :face_position_invalid,
      "error_face_position_too_small"       => :face_too_small,
      "error_below_min_image_size"          => :image_too_small
    }.freeze

    # Every rejection the head's orientation can explain. This is precisely
    # what face_angle_strictness_level governs, so it is also the set the
    # strictness ladder can retry.
    ANGLE_REASONS = %i[face_angle_upward face_angle_downward face_angle_leftward
                       face_angle_rightward face_tilt_left face_tilt_right
                       not_forward_facing face_position_invalid].freeze

    # The engine's own failure enum, from the published OpenAPI bundle rather
    # than the prose pages — which never listed it. Most of these are ours or
    # theirs and stay unclassified so they keep their own identity; only the
    # ones a shopper can actually act on are mapped.
    #
    #   error_no_face       no face at all. No strictness level conjures one.
    #   error_pose          the head's orientation — precisely what
    #                       face_angle_strictness_level governs, so retryable.
    #                       The enum carries no direction, unlike the file
    #                       validation codes.
    #   error_face_parsing  a face was found and could not be read: hair, a
    #                       hand, glasses, heavy shadow across it.
    #
    # Deliberately NOT mapped: error_download_image (the engine could not fetch
    # OUR url — an expired link is not the shopper's fault), error_decode_mask,
    # error_inference, error_upload, invalid_parameter, unknown_internal_error.
    # Dressing those up as face quality is the exact mistake this module exists
    # to prevent.
    ENGINE_CODES = {
      "error_no_face"               => :no_face,
      "error_pose"                  => :face_angle,
      "error_face_parsing"          => :face_not_parsable,
      "error_decode_image"          => :unsupported_format,
      "exceed_max_filesize"         => :image_too_large,
      "error_nsfw_content_detected" => :content_rejected,
      "exceed_nsfw_retry_limits"    => :content_rejected
    }.freeze

    # The other engine this client talks to. Same shape, different prefix.
    SKIN_ANALYSIS_CODES = {
      "error_src_face_too_small"    => :face_too_small,
      "error_src_face_out_of_bound" => :face_out_of_bound,
      "error_lighting_dark"         => :lighting_dark,
      "error_exceed_max_image_size" => :image_too_large
    }.freeze

    # Longest first, so error_face_position_too_small is not shadowed by
    # error_face_position_invalid's shorter prefix.
    ERROR_CODES = TONE_CODES.merge(SKIN_ANALYSIS_CODES).merge(ENGINE_CODES)
                            .sort_by { |code, _| -code.length }.to_h.freeze

    # Nothing outside the orientation family is worth re-running: a face
    # filling too little of the frame is still too small at `flexible`.
    RETRYABLE = ANGLE_REASONS

    # Each angle code carries its own correction, mirroring the engine's own
    # wording. This is the difference between "no pudimos leer tu foto" and
    # "bajá un poco la barbilla".
    GUIDANCE = {
      face_angle_upward:     "Bajá un poco la barbilla: la cara está muy inclinada hacia arriba.",
      face_angle_downward:   "Subí un poco la barbilla: la cara está muy inclinada hacia abajo.",
      face_angle_leftward:   "Girá la cabeza un poco a tu derecha.",
      face_angle_rightward:  "Girá la cabeza un poco a tu izquierda.",
      face_tilt_left:        "Enderezá la cabeza: está ladeada hacia la izquierda.",
      face_tilt_right:       "Enderezá la cabeza: está ladeada hacia la derecha.",
      face_angle:            "Mirá de frente a la cámara, sin inclinar ni girar la cabeza.",
      not_forward_facing:    "Mirá directamente a la cámara.",
      face_position_invalid: "Centrá el rostro y que se vea completo, de frente.",
      face_not_parsable:     "Despejá el rostro: sin pelo, manos ni sombras fuertes sobre la cara.",
      content_rejected:      "No pudimos usar esta foto. Probá con otra selfie.",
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
    #
    # The distance field has two spellings: the documented faceQualityChanged
    # payload calls it `position`, the SDK's own minimum-quality example and the
    # shipped bundle call it `area`. Both are read — dropping one would let a
    # failed check pass as an absent key.
    SDK_VERDICTS = {
      "position"  => { "toosmall" => :face_too_small,
                       "outofboundary" => :face_out_of_bound,
                       "notgood" => :face_position_invalid },
      "area"      => { "toosmall" => :face_too_small,
                       "outofboundary" => :face_out_of_bound,
                       "notgood" => :face_position_invalid },
      "frontal"   => { "notgood" => :not_forward_facing },
      # The Kit reports a single faceangle verdict with no direction, so this
      # stays the generic reason; only the engine can say which way.
      "faceangle" => { "notgood" => :face_angle },
      "lighting"  => { "notgood" => :lighting_dark },
      "nakedeye"  => { "notgood" => :eyes_closed }
    }.freeze

    # The Camera Kit's face-ratio presets, against the tone engine's own floor.
    #
    #   RELAXED 0.55  ·  MODERATE 0.65  ·  STRICT 0.75
    #
    # The engine requires more than 0.60, so RELAXED — the SDK's DEFAULT — sits
    # below the line and releases photos the engine then rejects. `moderate` is
    # the loosest preset that clears it. Kept here so the mismatch alert can say
    # whether a rejection was configuration rather than the shopper.
    QUALITY_PRESETS = { "relaxed" => 0.55, "moderate" => 0.65, "strict" => 0.75 }.freeze
    RECOMMENDED_QUALITY_LEVEL = "moderate"

    module_function

    # @return [Symbol, nil] a stable reason code, or nil when the failure is not
    #   about the face — a timeout, an auth error, unknown_internal_error.
    def classify(message)
      text = message.to_s.downcase
      ERROR_CODES.each { |code, reason| return reason if text.include?(code) }

      nil
    end

    def retryable?(reason) = RETRYABLE.include?(reason) || reason == :face_angle

    # Is this rejection about how the head is oriented? Used to decide whether
    # a looser strictness level is worth an extra task.
    def angle?(reason) = ANGLE_REASONS.include?(reason) || reason == :face_angle
    def guidance_for(reason) = GUIDANCE[reason]

    # True when the capture preset itself cannot satisfy the engine, whatever
    # the shopper does — a configuration fault, not a framing one.
    def preset_below_engine_floor?(level)
      ratio = QUALITY_PRESETS[level.to_s.downcase]
      !ratio.nil? && ratio < MIN_FACE_WIDTH_RATIO
    end

    def spec_for(feature) = SPECS.fetch(feature.to_s, UNKNOWN_SPEC)

    # Unknown feature, unknown rules: say yes and let the engine decide, rather
    # than refusing on a rule borrowed from a different endpoint.
    def format_supported?(content_type, feature: DEFAULT_FEATURE)
      formats = spec_for(feature)[:formats]
      return true if formats.nil?

      formats.include?(content_type.to_s.downcase)
    end

    # Checks a frame against the documented rules before a unit is spent on it.
    def frame_acceptable?(width:, height:, face_width: nil, feature: DEFAULT_FEATURE)
      spec = spec_for(feature)
      return false if [width, height].min < spec[:min_side]
      # Only enforced where the engine actually documents a rejection, and on
      # the axis it names: the face engines bound the SHORT side, cloth-v3
      # bounds the LONG one.
      return false if spec[:min_long_side] && [width, height].max < spec[:min_long_side]
      return false if spec[:max_long_side] && [width, height].max > spec[:max_long_side]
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
    #
    # Compared per family, not merely "did the SDK complain about anything".
    # The Kit objecting to the lighting while the engine rejects the angle is
    # still a disagreement about the angle — the signal worth escalating is
    # "our capture gate passed something this engine won't take".
    def mismatch?(checks, engine_reason)
      return false if engine_reason.nil?

      issues = issues_from_checks(checks)
      return true if issues.empty?

      angle?(engine_reason) ? issues.none? { |issue| angle?(issue) } : !issues.include?(engine_reason)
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
