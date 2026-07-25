# frozen_string_literal: true

module YouCam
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
