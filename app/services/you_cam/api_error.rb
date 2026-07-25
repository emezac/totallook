# frozen_string_literal: true

module YouCam
  # Anything the YouCam integration could not complete. The subclasses below it
  # exist so callers can tell a shopper's photo problem from a catalogue
  # problem from an empty account, because the remedies differ.
  class ApiError < StandardError; end
end
