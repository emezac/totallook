# frozen_string_literal: true

# Pulls a try-on result down from the engine and stores it.
#
# The engine's link is a pre-signed S3 url that expires in two hours, so the
# bytes have to be kept — but doing it inline added a download to the latency of
# every try-on. This runs it out of band.
#
# The gap costs nothing: VTOResult#displayable_image falls back to the engine's
# own url, which is valid for exactly the window this job has to run in. A
# shopper who looks immediately sees the image from S3; everyone after sees ours.
class VTOImageCaptureJob < ApplicationJob
  queue_as :default

  # Retried within the two-hour window, and only for failures that a retry can
  # plausibly fix. There is no point retrying a 403 on an expired signature.
  retry_on Errno::ETIMEDOUT, Net::OpenTimeout, Net::ReadTimeout,
           wait: :polynomially_longer, attempts: 4

  discard_on ActiveJob::DeserializationError

  def perform(vto_result_id)
    vto = VTOResult.find_by(id: vto_result_id)
    return if vto.nil? || vto.image.attached?

    # Past the window the link is dead, and re-running only burns retries. The
    # record keeps its url as provenance either way.
    unless vto.source_url_live?
      Rails.logger.warn("[VTOImageCapture] #{vto.id}: engine link expired before capture")
      Agentkit::Telemetry.emit("totallook.vto.image_expired",
                               dims: { vto_result_id: vto.id }, measures: { count: 1 })
      return
    end

    captured = vto.capture_image!
    Agentkit::Telemetry.emit("totallook.vto.image_captured",
                             dims: { ok: captured }, measures: { count: 1 })
  end
end
