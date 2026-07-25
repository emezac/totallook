# frozen_string_literal: true

module YouCam
  # A failure that is ours, not the shopper's.
  #
  # An empty credit balance or a bad API key cannot be fixed by taking a better
  # photo, so these must never be dressed up as face quality, never be retried,
  # and never be answered with "look straight at the camera". They should
  # degrade to the fashion-only path immediately and tell the operator.
  class AccountError < ApiError
    # The documented error_code values that mean "the account cannot run this".
    CODES = {
      "CreditInsufficiency" => :credit_exhausted,
      # The 401 body carries error: "Unauthorized" with error_code:
      # "InvalidAccessToken". Both spellings map here so neither slips past.
      "InvalidAccessToken"  => :invalid_api_key,
      "Unauthorized"        => :invalid_api_key
    }.freeze

    attr_reader :code, :status

    def initialize(message = nil, code: nil, status: nil)
      @code   = code
      @status = status
      super(message)
    end

    def reason            = CODES.fetch(code, :account_problem)
    def credit_exhausted? = reason == :credit_exhausted

    # What an operator needs to read at 3am, not what a shopper needs.
    def operator_guidance
      case reason
      when :credit_exhausted then "YouCam units exhausted. Top up at yce.makeupar.com to restore analysis."
      when :invalid_api_key  then "YOUCAM_API was rejected. Check the key at yce.makeupar.com/api-console."
      else "YouCam refused the request (#{code}). Check the API console."
      end
    end
  end
end
