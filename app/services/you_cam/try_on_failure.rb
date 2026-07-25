# frozen_string_literal: true

module YouCam
  # Why this is not part of FaceQuality.
  #
  # cloth-v3 and skin-tone-analysis both publish a code called `error_pose`, and
  # it does not mean the same thing:
  #
  #   skin-tone-analysis  the HEAD's angle — pitch, yaw, roll. Exactly what
  #                       face_angle_strictness_level relaxes, so it is worth
  #                       another attempt at a looser level.
  #   cloth-v3            "the pose could not be detected from the uploaded
  #                       human SRC image" — the BODY. Standing, facing
  #                       forward, upper body in frame. There is no strictness
  #                       parameter to relax, and answering it with "tilt your
  #                       chin down" would be nonsense.
  #
  # Sharing one table would have made that collision invisible. Keeping the
  # vocabularies apart makes it impossible.
  #
  # `error_below_min_image_size` collides too, with different thresholds: 320px
  # for tone, 128px here.
  module TryOnFailure
    # Preprocess and engine families, both documented for cloth-v3. They use the
    # same error_snake_case convention as the face engines — unlike 2d-vto,
    # which uses SCREAMING_SNAKE.
    CODES = {
      "error_apply_region_mismatch" => :garment_region_mismatch,
      "error_nsfw_content_detected" => :content_rejected,
      "error_below_min_image_size"  => :image_too_small,
      "error_download_image"        => :image_unreachable,
      "error_editing_failed"        => :edit_ineffective,
      "exceed_max_filesize"         => :image_too_large,
      "error_invalid_ref"           => :garment_image_invalid,
      "error_invalid_src"           => :source_not_usable,
      "error_pose"                  => :body_pose_undetected
    }.sort_by { |code, _| -code.length }.to_h.freeze

    # Whose problem it is decides who gets told. A bad catalogue photo is the
    # store's to fix and a shopper can do nothing about it; showing them
    # "try another photo" would send them in circles.
    OPERATOR_REASONS = %i[garment_image_invalid garment_region_mismatch
                          image_unreachable].freeze

    SHOPPER_GUIDANCE = {
      body_pose_undetected: "Pará de frente a la cámara, de pie y con los hombros visibles.",
      source_not_usable:    "Necesitamos una foto de medio cuerpo: del pecho hacia arriba, de frente.",
      content_rejected:     "No pudimos usar esta foto. Probá con otra.",
      image_too_small:      "La foto tiene poca resolución. Usá al menos 512×384.",
      image_too_large:      "La foto es demasiado grande: máximo 4096px de lado y 10MB.",
      edit_ineffective:     "No logramos un resultado distinto de tu foto original. Probá con otra prenda."
    }.freeze

    OPERATOR_GUIDANCE = {
      garment_image_invalid:   "La imagen de la prenda no sirve para try-on: debe mostrar una sola " \
                               "prenda de frente, sin recortes ni composiciones.",
      garment_region_mismatch: "La prenda no cubre la zona pedida (por ejemplo, una prenda de medio " \
                               "cuerpo para un try-on de cuerpo entero). Revisá la categoría del SKU.",
      image_unreachable:       "El motor no pudo descargar la imagen. Verificá que la URL sea pública " \
                               "y que no haya expirado."
    }.freeze

    module_function

    # @return [Symbol, nil] nil when the failure is not about the images —
    #   invalid_parameter and unknown_internal_error stay ours.
    def classify(message)
      text = message.to_s.downcase
      CODES.each { |code, reason| return reason if text.include?(code) }

      nil
    end

    def operator?(reason)  = OPERATOR_REASONS.include?(reason)
    def shopper?(reason)   = SHOPPER_GUIDANCE.key?(reason)
    def guidance_for(reason) = SHOPPER_GUIDANCE[reason] || OPERATOR_GUIDANCE[reason]
  end

  # A try-on the engine could not produce. Distinct from FaceQualityError
  # because the remedies are different and, for half of these, the person who
  # can act is the store rather than the shopper.
  class TryOnError < ApiError
    attr_reader :reason, :category

    def initialize(message = nil, reason: nil, category: nil)
      @reason   = reason
      @category = category
      super(message)
    end

    def operator?  = TryOnFailure.operator?(reason)
    def guidance   = TryOnFailure.guidance_for(reason)
  end
end
