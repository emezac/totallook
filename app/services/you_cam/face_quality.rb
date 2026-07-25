# frozen_string_literal: true

module YouCam
  # Face-quality policy for the PerfectCorp analysis engines.
  #
  # The codes below are the documented ones. An earlier version of this file
  # guessed them from a comment elsewhere in the codebase and matched none of
  # the five the engine actually returns, so every face rejection fell through
  # unclassified — no reason, no guidance, no retry.
  #
  # Three layers of defence, cheapest first:
  #
  #   1. Capture time — the JS Camera Kit only releases a photo that meets the
  #      standard (see SkinCapture). The thresholds it enforces are the
  #      documented ones: face width > 60% of image width, short side >= 480px
  #      (SD) or 1080px (HD), even lighting, front-facing, eyes open.
  #   2. Analysis time — `face_angle_strictness_level` is a documented input of
  #      the Facial Color Tones Analyzer: "strict, high, medium, low to
  #      flexible… applies to face angle detection, including pitch, yaw and
  #      roll. The default setting is high." We were never sending it.
  #   3. Fallback — the existing fashion-only path, now recorded rather than
  #      silent.
  module FaceQuality
    STRICTNESS_LEVELS = %w[strict high medium low flexible].freeze
    DEFAULT_STRICTNESS = "high"

    # The face must fill this much of the image WIDTH. Documented threshold,
    # not a guess: "The width of the face needs to be greater than 60% of the
    # width of the image." The recommended range is 60–80%.
    MIN_FACE_WIDTH_RATIO = 0.60

    # Minimum short side, by engine tier. Beyond MAX_LONG_SIDE the API resizes
    # on its own, so it is a hint rather than a rejection.
    MIN_SHORT_SIDE = { sd: 480, hd: 1080 }.freeze
    MAX_LONG_SIDE  = 2560

    # Documented error codes. Matched on the code itself so a change in the
    # surrounding message text cannot silently break classification.
    ERROR_CODES = {
      "error_src_face_too_small"     => :face_too_small,
      "error_src_face_out_of_bound"  => :face_out_of_bound,
      "error_lighting_dark"          => :lighting_dark,
      "error_below_min_image_size"   => :image_too_small,
      "error_exceed_max_image_size"  => :image_too_large
    }.freeze

    # Relaxing the angle check cannot rescue any of the documented failures: a
    # face that fills too little of the frame is still too small at `flexible`.
    # The ladder exists for the angle rejection the Facial Color Tones engine
    # applies through face_angle_strictness_level, which has no published code —
    # hence a pattern here rather than an exact match.
    ANGLE_PATTERNS = {
      /face_angle|not_frontal|frontal|pitch|yaw|roll/ => :face_angle
    }.freeze

    # Everything the shopper can act on, phrased as an instruction. Taken from
    # the vendor's own shooting guidance.
    GUIDANCE = {
      face_too_small:    "Acercate: el rostro debe ocupar más del 60% del ancho de la foto.",
      face_out_of_bound: "Centrá el rostro; parte de la cara queda fuera del encuadre.",
      lighting_dark:     "Buscá un ambiente bien iluminado, con luz pareja y sin contraluz.",
      image_too_small:   "La foto tiene poca resolución. Usá la cámara en calidad alta.",
      image_too_large:   "La foto excede el tamaño admitido.",
      face_angle:        "Mirá de frente a la cámara, sin inclinar ni girar la cabeza.",
      no_face:           "No detectamos un rostro en la imagen.",
      multiple_faces:    "Detectamos más de un rostro; enviá una foto individual.",
      eyes_closed:       "Mantené los ojos abiertos y mirando a la cámara."
    }.freeze

    # Advice the vendor gives for a good capture, worth showing before the
    # shopper takes the photo rather than after it is rejected.
    SHOOTING_TIPS = [
      "Sacate los anteojos.",
      "Despejá la frente: el flequillo no debe taparla.",
      "Sin maquillaje, para un resultado más preciso.",
      "Boca cerrada, ojos abiertos, expresión neutra.",
      "Preferí orientación vertical antes que horizontal."
    ].freeze

    # What the Camera Kit reports at capture time, mapped onto the same reason
    # codes. Read from the shipped SDK bundle: the checker emits
    # { hasFace, area, frontal, lighting, nakedeye, faceangle } with values
    # good | notgood | ok | toosmall | outofboundary.
    #
    # One taxonomy on both sides is the point: it turns "the SDK said fine and
    # the engine said no" into a comparable pair.
    SDK_VERDICTS = {
      "area"      => { "toosmall" => :face_too_small,
                       "outofboundary" => :face_out_of_bound,
                       "notgood" => :face_out_of_bound },
      "frontal"   => { "notgood" => :face_angle },
      "faceangle" => { "notgood" => :face_angle },
      "lighting"  => { "notgood" => :lighting_dark },
      "nakedeye"  => { "notgood" => :eyes_closed }
    }.freeze

    module_function

    # @return [Symbol, nil] a stable reason code, or nil when the failure is
    #   not about the face at all — a timeout, an auth error, or the engine's
    #   own unknown_internal_error.
    def classify(message)
      text = message.to_s.downcase

      ERROR_CODES.each { |code, reason| return reason if text.include?(code) }
      ANGLE_PATTERNS.each { |pattern, reason| return reason if text.match?(pattern) }

      nil
    end

    # Only the angle family is worth re-running at a looser strictness. The
    # documented failures describe the photo itself and need a new photo.
    def retryable?(reason) = ANGLE_PATTERNS.value?(reason)

    def guidance_for(reason) = GUIDANCE[reason]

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

    # Does a frame meet the documented requirements? Used to reject a photo
    # before spending a unit on it.
    def frame_acceptable?(width:, height:, face_width: nil, tier: :sd)
      return false if [width, height].min < MIN_SHORT_SIDE.fetch(tier)
      return true if face_width.nil?

      (face_width.to_f / width) > MIN_FACE_WIDTH_RATIO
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
