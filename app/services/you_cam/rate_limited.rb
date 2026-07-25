# frozen_string_literal: true

module YouCam
  # HTTP 429. The one failure here that is genuinely worth retrying on its own,
  # because nothing about the request needs to change.
  class RateLimited < ApiError
    attr_reader :retry_after

    def initialize(message = nil, retry_after: nil)
      @retry_after = retry_after
      super(message)
    end
  end
end
