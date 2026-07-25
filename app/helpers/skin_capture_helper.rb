# frozen_string_literal: true

module SkinCaptureHelper
  # Data attributes for the guided-capture controller.
  #
  # Returns the hash meant for a `data:` option — Rails adds the `data-` prefix.
  # Handing these to `tag.attributes` directly renders bare `controller="…"`
  # attributes that Stimulus never sees, which is exactly how the controller
  # silently failed to mount the first time.
  #
  # The licence key here is the Camera Kit's own, never YOUCAM_API: that one is
  # a server credential and putting it in the page would hand every visitor our
  # backend token. With no Camera Kit key configured the controller falls back
  # to the platform camera on its own.
  def skin_capture_data(consumer_ref: nil, analyse: true)
    ck = Rails.application.config.x.camera_kit

    {
      controller: "skin-capture",
      "skin-capture-endpoint-value": skin_captures_path,
      "skin-capture-analyse-value": analyse,
      "skin-capture-consumer-ref-value": consumer_ref
    }.tap do |data|
      next unless ck.enabled

      data[:"skin-capture-sdk-url-value"] = ck.sdk_url
      data[:"skin-capture-license-key-value"] = ck.license_key
    end.compact
  end

  def camera_kit_enabled? = Rails.application.config.x.camera_kit.enabled
end
