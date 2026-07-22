# frozen_string_literal: true

class StylingVTOAgent < ApplicationAgent
  def call(consumer, garment, body_photo_url:)
    result = you_cam.apparel_vto(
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
