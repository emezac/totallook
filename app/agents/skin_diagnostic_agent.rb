# frozen_string_literal: true

class SkinDiagnosticAgent < ApplicationAgent
  # A diagnosis is an audit record, not something anyone searches semantically:
  # keep the row, skip the vector.
  memory_policy embedding: :never

  # `capture` is a SkinCapture when the photo came through a guided flow (the
  # JS Camera Kit), which means it already passed face-quality checks at capture
  # time. `selfie_url` remains supported for A2A callers that hand us a URL.
  def call(consumer, selfie_url: nil, capture: nil)
    capture ||= implicit_capture(consumer, selfie_url)
    source = capture&.analysable || selfie_url
    raise ArgumentError, "a selfie_url or a capture is required" if source.blank?

    color_data = you_cam.facial_color_tones(image_url: source, strictness: strictness_for(capture))
    skin_data  = you_cam.skin_analysis(image_url: source)

    profile = consumer.skin_profiles.create!(
      undertone:          color_data["undertone"],
      seasonal_palette:   color_data["seasonal_palette"],
      skin_concerns:      Array(skin_data["concerns"]),
      raw_youcam_response: color_data.merge(skin_data),
      analyzed_at:        Time.current
    )
    capture&.mark_analysed!(profile)

    memorize!(
      "Consumer #{consumer.id}: #{profile.undertone} undertone, #{profile.seasonal_palette} palette, " \
      "skin concerns: #{profile.skin_concerns.join(', ').presence || 'none'}.",
      tags: ["skin_profile", "consumer_#{consumer.id}"],
      type: "observation",
      confidence: 0.85
    )

    profile
  rescue YouCam::FaceQualityError => e
    record_quality_failure(capture, e)
    raise
  rescue YouCam::AccountError => e
    # Not the shopper's problem and not this capture's. Nothing about the photo
    # explains it, so the capture is left alone rather than marked failed.
    record_account_failure(e)
    raise
  end

  private

  # An attested capture has already been checked at source, so a rejection here
  # is a disagreement between the SDK and the engine — worth surfacing, not
  # worth loosening. A raw URL gets the operator's configured ladder.
  def strictness_for(capture)
    capture&.attested? ? YouCam::FaceQuality::DEFAULT_STRICTNESS : nil
  end

  def implicit_capture(consumer, selfie_url)
    return nil if selfie_url.blank? || current_account.nil?

    SkinCapture.create!(account: current_account, consumer: consumer,
                        source: "url", status: "unverified", image_url: selfie_url)
  rescue ActiveRecord::ActiveRecordError => e
    Rails.logger.warn("[SkinDiagnostic] could not record capture: #{e.message}")
    nil
  end

  # An empty balance or a rejected key stops every shopper, not one. The point
  # of raising it here is that the operator hears about it from the first
  # failed request rather than from a drop in conversions.
  def record_account_failure(error)
    Agentkit::Telemetry.emit(
      "totallook.youcam.account_error",
      dims: { reason: error.reason, code: error.code, status: error.status },
      measures: { count: 1 }
    )

    suggest!(
      type: "youcam_account_error",
      title: error.credit_exhausted? ? "Sin unidades de YouCam" : "YouCam rechazó la petición",
      description: error.operator_guidance,
      priority: "high",
      # One alert per reason per day: this fires on every request until it is
      # fixed, and an inbox full of identical rows helps nobody.
      idempotency_key: "youcam_account:#{error.reason}:#{Date.current}",
      payload: { "reason" => error.reason.to_s, "code" => error.code,
                 "status" => error.status }
    )
  end

  def record_quality_failure(capture, error)
    capture&.mark_failed!(reason: error.reason, strictness: error.strictness)

    Agentkit::Telemetry.emit(
      "totallook.skin_tone.failed",
      dims: { reason: error.reason, strictness: error.strictness,
              source: capture&.source || "url", attested: capture&.attested? || false },
      measures: { count: 1 }
    )

    # A photo the Camera Kit certified and the engine then refused is the
    # interesting case: it means the two disagree, and a human should see it.
    # If the Kit had already flagged something, there is no contradiction — the
    # capture simply should not have been submitted.
    return unless capture&.attested? && capture.contradicts?(error.reason)

    suggest!(
      type: "capture_quality_mismatch",
      title: "Captura validada rechazada por el motor",
      description: "El Camera Kit aprobó la foto pero el análisis la rechazó " \
                   "por #{error.reason}. #{error.guidance}",
      priority: "medium",
      suggestable: capture,
      idempotency_key: "capture_mismatch:#{capture.id}",
      payload: { "capture_id" => capture.id, "reason" => error.reason.to_s,
                 "strictness" => error.strictness, "checks" => capture.checks }
    )
  end
end
