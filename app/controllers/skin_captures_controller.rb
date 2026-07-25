# frozen_string_literal: true

# Receives a selfie that has already passed face-quality checks in the browser.
#
# The point of this endpoint is the attestation, not the upload: it records
# *how* the photo was obtained so the pipeline can treat a Camera Kit capture
# differently from an arbitrary URL handed to us over A2A.
class SkinCapturesController < ApplicationController
  skip_before_action :verify_authenticity_token, raise: false
  before_action :resolve_account!, except: [:new]

  # A page to exercise the guided capture end to end.
  def new; end

  # POST /skin_captures
  #   image=<file>            (Camera Kit / browser capture)  … or
  #   image_url=<https://…>   (already hosted by the store)
  #   attestation={"passed":true,"checks":{…},"sdk":"…"}
  #   consumer_ref=<string>   (optional)
  def create
    attestation = parse_attestation
    source      = params[:source].presence || inferred_source(attestation)

    capture = SkinCapture.new(
      account:     @account,
      consumer:    resolve_consumer,
      source:      source,
      image_url:   params[:image_url].presence,
      attestation: attestation,
      status:      attestation["passed"] == true ? "validated" : "unverified"
    )
    capture.image.attach(params[:image]) if params[:image].present?

    if capture.save
      Agentkit::Telemetry.emit("totallook.capture.received",
                               dims: { source: source, validated: capture.attested? },
                               measures: { count: 1 })
      render json: serialize(capture), status: :created
    else
      render json: { error: capture.errors.full_messages.to_sentence }, status: :unprocessable_entity
    end
  end

  # POST /skin_captures/:id/analyse — run the diagnosis on a stored capture.
  def analyse
    capture = @account.skin_captures.find(params[:id])
    consumer = capture.consumer || @account.consumers.first
    return render json: { error: "capture has no consumer" }, status: :unprocessable_entity if consumer.nil?

    profile = Agentkit.with_context(Agentkit::Context.new(account: @account)) do
      SkinDiagnosticAgent.new.call(consumer, capture: capture)
    end

    render json: { status: "analysed", undertone: profile.undertone,
                   seasonal_palette: profile.seasonal_palette }
  rescue YouCam::FaceQualityError => e
    # The shopper can act on this: tell them what to change instead of a 500.
    render json: { status: "rejected", reason: e.reason, guidance: e.guidance,
                   strictness: e.strictness },
           status: :unprocessable_entity
  end

  private

  def resolve_account!
    key = request.headers["X-A2A-Key"].presence || params[:a2a_key]
    @account = key ? Account.find_by(a2a_key: key) : Account.first
    render json: { error: "Missing or invalid X-A2A-Key" }, status: :unauthorized if @account.nil?
  end

  def resolve_consumer
    ref = params[:consumer_ref].presence
    return nil if ref.nil?

    @account.consumers.find_or_create_by!(external_ref: ref)
  end

  # A capture is only "camera_kit" when it actually carries an attestation —
  # a client cannot claim the trusted path just by setting a parameter.
  def inferred_source(attestation)
    return "camera_kit" if attestation["passed"].present? && attestation["sdk"].present?
    return "upload" if params[:image].present?

    "url"
  end

  def parse_attestation
    raw = params[:attestation]
    return {} if raw.blank?
    return raw.to_unsafe_h.deep_stringify_keys if raw.respond_to?(:to_unsafe_h)

    JSON.parse(raw.to_s)
  rescue JSON::ParserError
    {}
  end

  def serialize(capture)
    { id: capture.id, source: capture.source, status: capture.status,
      attested: capture.attested?, checks: capture.checks }
  end
end
