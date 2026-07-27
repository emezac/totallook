# frozen_string_literal: true

# Public B2B front door. The shopper experience deliberately lives in a
# separate, retailer-branded demo so this page describes the platform rather
# than pretending TotalLook is a consumer destination.
class LandingController < ApplicationController
  def index
    @brands_count   = safe { Account.count }
    @garments_count = safe { Garment.count }
    @looks_count    = safe { TotalLookRecommendation.count }
    @avg_fit        = safe { VTOResult.average(:fit_confidence)&.round(2) }
  end

  private

  # Swallow DB errors so the marketing page renders even before setup.
  def safe(fallback = nil)
    yield
  rescue StandardError
    fallback
  end
end
