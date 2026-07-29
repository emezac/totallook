# frozen_string_literal: true

class StylingVTOAgent < ApplicationAgent
  # Try-on observations are what feed the nightly style consolidation, so they
  # are stored and become searchable only once dreaming promotes them into a
  # brand pattern. Repeated try-ons of the same SKU dedupe by content hash.
  memory_policy embedding: :on_promotion

  # category defaults to the garment's own category, resolved to the right
  # YouCam VTO feature (clothes, shoes, bag, accessory, …). Pass an explicit
  # category to override.
  def call(consumer, garment, body_photo_url:, category: nil, gender: nil)
    result = you_cam.try_on(
      category:          category || garment.category,
      person_image_url:  body_photo_url,
      garment_image_url: garment.image_url,
      gender:             gender
    )

    vto = VTOResult.create!(
      consumer: consumer,
      garment:  garment,
      try_on_image_url: result["try_on_image_url"],
      fit_confidence:   result["fit_confidence"],
      raw_youcam_response: result
    )

    # Out of band: the engine's link stays valid for two hours, and
    # displayable_image falls back to it until our copy lands — so the shopper
    # never waits for a download that the request does not need.
    VTOImageCaptureJob.perform_later(vto.id)

    memorize!(
      "Consumer #{consumer.id} tried on #{garment.name} (SKU #{garment.sku}): " \
      "fit confidence #{vto.fit_confidence}.",
      tags: ["vto", "consumer_#{consumer.id}", garment.sku],
      type: "observation",
      confidence: vto.fit_confidence
    )

    vto
  rescue YouCam::TryOnError => e
    record_try_on_failure(garment, e)
    raise
  end

  private

  # Half of these failures are the store's, not the shopper's. A product photo
  # that shows half a garment for a full-body try-on will fail for every single
  # shopper who asks, and no amount of retaking their selfie fixes it — so the
  # ones an operator can act on become an alert against the SKU.
  def record_try_on_failure(garment, error)
    Agentkit::Telemetry.emit(
      "totallook.vto.failed",
      dims: { reason: error.reason, category: error.category, sku: garment.sku,
              actor: error.operator? ? "operator" : "shopper" },
      measures: { count: 1 }
    )

    return unless error.operator?

    suggest!(
      type: "vto_catalogue_problem",
      title: "La imagen de #{garment.name} no sirve para try-on",
      description: "#{error.guidance} (SKU #{garment.sku}, categoría #{error.category})",
      priority: "medium",
      suggestable: garment,
      # Per garment and reason: it fails identically for everyone until the
      # photo is replaced.
      idempotency_key: "vto_catalogue:#{garment.id}:#{error.reason}",
      payload: { "garment_id" => garment.id, "sku" => garment.sku,
                 "reason" => error.reason.to_s, "category" => error.category }
    )
  end
end
