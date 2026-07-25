# frozen_string_literal: true

module SkinCaptureHelper
  # Data attributes for the guided-capture controller.
  #
  # The licence key here is the Camera Kit's own, never YOUCAM_API: that one is
  # a server credential and putting it in the page would hand every visitor our
  # backend token. When no Camera Kit key is configured the controller falls
  # back to the platform camera on its own.
  def skin_capture_attributes(consumer_ref: nil, analyse: true)
    ck = Rails.application.config.x.camera_kit

    {
      controller: "skin-capture",
      "skin-capture-endpoint-value": skin_captures_path,
      "skin-capture-analyse-value": analyse,
      "skin-capture-consumer-ref-value": consumer_ref
    }.tap do |attrs|
      next unless ck.enabled

      attrs[:"skin-capture-sdk-url-value"] = ck.sdk_url
      attrs[:"skin-capture-license-key-value"] = ck.license_key
    end.compact
  end

  def camera_kit_enabled? = Rails.application.config.x.camera_kit.enabled
end
