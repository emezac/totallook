# frozen_string_literal: true

module YouCam
  # Face-quality policy for skin-tone analysis.
  #
  # The colour-tone engine rejects a selfie whose face is too small, angled or
  # not facing forward. Until now that surfaced as an opaque YouCam::ApiError
  # and the pipeline simply degraded to fashion-only — which is correct
  # behaviour but hides *why* it happened and how often.
  #
  # Three layers of defence, cheapest first:
  #
  #   1. Capture time — the JS Camera Kit guides the user and only releases a
  #      photo that meets the standard (see SkinCapture).
  #   2. Analysis time — `face_angle_strictness_level` is a documented input of
  #      the AI Facial Color Tones Analyzer: "ranging from strict, high, medium,
  #      low to flexible… applies to face angle detection, including pitch, yaw
  #      and roll. The default setting is high." We were never sending it, so
  #      every request ran at `high` and a mildly tilted head failed outright.
  #   3. Fallback — the existing fashion-only path, now recorded rather than
  #      silent.
  module FaceQuality
    # Documented values, most to least strict. A stricter level yields more
    # accurate attributes, so we start where the operator configured us and
    # walk down only as far as allowed.
    STRICTNESS_LEVELS = %w[strict high medium low flexible].freeze
    DEFAULT_STRICTNESS = "high"

    # The engine reports failures as bare codes such as
    # "error_face_position_too_small". Only the angle/position family is worth
    # retrying at a looser level; a missing face or an unreadable file is not.
    RETRYABLE = {
      /face_position_too_small/    => :face_too_small,
      /face_angle|pitch|yaw|roll/  => :face_angle,
      /face_position/              => :face_position,
      /face_not_frontal|frontal/   => :not_frontal
    }.freeze

    FATAL = {
      /no_face|face_not_detected|nonface/ => :no_face,
      /multiple_face/                     => :multiple_faces,
      /image_too_small|resolution/        => :resolution,
      /file|format|corrupt/               => :unreadable
    }.freeze

    # Human-facing guidance, so the store can tell the shopper what to change
    # instead of just failing.
    GUIDANCE = {
      face_too_small: "Acercá la cámara: el rostro debe ocupar buena parte del encuadre.",
      face_angle:     "Mirá de frente a la cámara, sin inclinar ni girar la cabeza.",
      face_position:  "Centrá el rostro en el encuadre.",
      not_frontal:    "Necesitamos una foto de frente, no de perfil.",
      no_face:        "No detectamos un rostro en la imagen.",
      multiple_faces: "Detectamos más de un rostro; enviá una foto individual.",
      resolution:     "La imagen es demasiado pequeña para analizar el tono de piel.",
      unreadable:     "No pudimos leer el archivo de imagen."
    }.freeze

    module_function

    # @return [Symbol, nil] a stable reason code, or nil when the message is
    #   not a face-quality problem at all.
    def classify(message)
      text = message.to_s.downcase
      RETRYABLE.each { |pattern, reason| return reason if text.match?(pattern) }
      FATAL.each     { |pattern, reason| return reason if text.match?(pattern) }

      nil
    end

    def retryable?(reason) = RETRYABLE.value?(reason)
    def guidance_for(reason) = GUIDANCE[reason]

    # The levels to try, starting at `from` and stopping at `floor`. Returns
    # just `[from]` when the operator does not want any relaxation, which keeps
    # attribute accuracy maximal at the cost of more fallbacks.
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

    # Operator configuration. `SKIN_TONE_STRICTNESS_FLOOR` is opt-in: without
    # it the behaviour is exactly what it was before, one attempt at `high`.
    def configured_ladder
      ladder(from: ENV.fetch("SKIN_TONE_STRICTNESS", DEFAULT_STRICTNESS),
             floor: ENV["SKIN_TONE_STRICTNESS_FLOOR"])
    end
  end
end
