# frozen_string_literal: true

# A retailer-branded reference storefront. It demonstrates where the shopper
# actually starts: inside the retailer's own experience. TotalLook remains the
# tenant-aware A2A gateway behind the interaction.
class StorefrontController < ApplicationController
  layout "storefront"

  DEMO_SLUG = ENV.fetch("PLAYGROUND_DEMO_SLUG", "aurora-atelier")

  def index
    @store = safe { Account.find_by(slug: DEMO_SLUG) }
    @playground_key = @store&.a2a_key
    @tuxedos = safe([]) do
      @store ? @store.garments.where(category: "mens_tuxedo").order(:sku).to_a : []
    end
    @garments = safe([]) do
      if @tuxedos.any?
        @tuxedos
      elsif @store
        @store.garments.where.not(image_url: [nil, ""]).order(:sku).limit(4).to_a
      else
        []
      end
    end
    @consumer_ref = "demo_session_#{SecureRandom.hex(8)}"
    @youcam_mode = ENV.fetch("YOUCAM_MODE", "fake")
    @demo_face_url = "#{request.base_url}/demo-assets/aurora-demo-face.jpg"
    @demo_body_url = "#{request.base_url}/demo-assets/aurora-demo-body.png"
  end

  private

  def safe(fallback = nil)
    yield
  rescue StandardError
    fallback
  end
end
