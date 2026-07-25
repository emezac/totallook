# frozen_string_literal: true

module YouCam
  # A face that the engine could not read. Carries a stable reason code and the
  # strictness level in force, so the caller can decide between retrying,
  # asking the shopper for a better photo, or degrading to fashion-only.
  class FaceQualityError < ApiError
    attr_reader :reason, :strictness

    def initialize(message = nil, reason: nil, strictness: nil)
      @reason     = reason
      @strictness = strictness
      super(message)
    end

    def retryable? = FaceQuality.retryable?(reason)
    def guidance   = FaceQuality.guidance_for(reason)
  end
end
