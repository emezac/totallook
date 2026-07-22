# frozen_string_literal: true

module YouCam
  class ApiError < StandardError; end

  def self.client
    ENV.fetch("YOUCAM_MODE", "fake") == "real" ? RealClient.new : FakeClient.new
  end

  class Base
    def facial_color_tones(image_url:)
      raise NotImplementedError
    end

    def apparel_vto(person_image_url:, garment_image_url:)
      raise NotImplementedError
    end

    def skin_analysis(image_url:)
      raise NotImplementedError
    end
  end
end
