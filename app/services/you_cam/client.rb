# frozen_string_literal: true

module YouCam
  # The port every YouCam adapter implements.
  class Client
    # `strictness` is the documented face_angle_strictness_level; nil lets the
    # client apply the operator's configured ladder.
    def facial_color_tones(image_url:, strictness: nil)
      raise NotImplementedError
    end

    # Face-less virtual try-on for any supported category.
    def try_on(category:, person_image_url:, garment_image_url:, gender: nil)
      raise NotImplementedError
    end

    # Back-compat alias for the original clothing-only entry point.
    def apparel_vto(person_image_url:, garment_image_url:)
      try_on(category: "cloth", person_image_url: person_image_url, garment_image_url: garment_image_url)
    end

    def skin_analysis(image_url:)
      raise NotImplementedError
    end
  end
end
