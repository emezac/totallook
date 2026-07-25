# frozen_string_literal: true

class StylingVTOAgent < ApplicationAgent
  # Try-on observations are what feed the nightly style consolidation, so they
  # are stored and become searchable only once dreaming promotes them into a
  # brand pattern. Repeated try-ons of the same SKU dedupe by content hash.
  memory_policy embedding: :on_promotion

  # category defaults to the garment's own category, resolved to the right
  # YouCam VTO feature (clothes, shoes, bag, accessory, …). Pass an explicit
  # category to override.
  def call(consumer, garment, body_photo_url:, category: nil)
    result = you_cam.try_on(
      category:          category || garment.category,
      person_image_url:  body_photo_url,
      garment_image_url: garment.image_url
    )

    vto = VTOResult.create!(
      consumer: consumer,
      garment:  garment,
      try_on_image_url: result["try_on_image_url"],
      fit_confidence:   result["fit_confidence"],
      raw_youcam_response: result
    )

    memorize!(
      "Consumer #{consumer.id} tried on #{garment.name} (SKU #{garment.sku}): " \
      "fit confidence #{vto.fit_confidence}.",
      tags: ["vto", "consumer_#{consumer.id}", garment.sku],
      type: "observation",
      confidence: vto.fit_confidence
    )

    vto
  end
end
