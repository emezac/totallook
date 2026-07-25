# frozen_string_literal: true

# Public storefront — the fashion-editorial front door. Presents the platform's
# AI capabilities as "collections" and offers a live try-on playground.
class LandingController < ApplicationController
  # The one tenant whose credential may appear on a public page.
  DEMO_SLUG = ENV.fetch("PLAYGROUND_DEMO_SLUG", "zara-chic")

  def index
    @brands_count   = safe { Account.count }
    @garments_count = safe { Garment.count }
    @looks_count    = safe { TotalLookRecommendation.count }
    @avg_fit        = safe { VTOResult.average(:fit_confidence)&.round(2) }

    # Featured garments across all brands — the storefront's "product wall".
    @featured = safe([]) do
      Garment.where.not(image_url: [nil, ""]).order("RANDOM()").limit(8).to_a
    end

    # A recent delivered look, to show the pipeline's output as an editorial.
    @featured_look = safe do
      TotalLookRecommendation.includes(:garment, :vto_result, :skin_profile)
                             .where(status: %w[delivered pending_hitl])
                             .order(created_at: :desc).first
    end

    # Demo tenant powering the live playground.
    #
    # The key on this page is published deliberately — the playground is public
    # and the demo tenant exists to be poked at. The `|| Account.first` fallback
    # that used to be here was not deliberate: with no demo tenant seeded it
    # rendered a REAL store's a2a_key, the credential partners authenticate
    # with, on a public page. No demo tenant now means no key.
    demo = safe { Account.find_by(slug: DEMO_SLUG) }
    @demo_account = demo
    @playground_key = demo&.a2a_key
    @playground_garments = safe([]) do
      demo ? demo.garments.where.not(image_url: [nil, ""]).order(:sku).limit(4).to_a : []
    end

    @youcam_mode = ENV.fetch("YOUCAM_MODE", "fake")
  end

  private

  # Swallow DB errors so the marketing page renders even before setup.
  def safe(fallback = nil)
    yield
  rescue StandardError
    fallback
  end
end
