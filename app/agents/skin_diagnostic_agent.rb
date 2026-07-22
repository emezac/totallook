# frozen_string_literal: true

class SkinDiagnosticAgent < ApplicationAgent
  def call(consumer, selfie_url:)
    color_data = you_cam.facial_color_tones(image_url: selfie_url)
    skin_data  = you_cam.skin_analysis(image_url: selfie_url)

    profile = consumer.skin_profiles.create!(
      undertone:          color_data["undertone"],
      seasonal_palette:   color_data["seasonal_palette"],
      skin_concerns:      Array(skin_data["concerns"]),
      raw_youcam_response: color_data.merge(skin_data),
      analyzed_at:        Time.current
    )

    memorize!(
      "Consumer #{consumer.id}: #{profile.undertone} undertone, #{profile.seasonal_palette} palette, " \
      "skin concerns: #{profile.skin_concerns.join(', ').presence || 'none'}.",
      tags: ["skin_profile", "consumer_#{consumer.id}"],
      type: "observation",
      confidence: 0.85
    )

    profile
  end
end
