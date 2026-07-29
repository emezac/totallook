# frozen_string_literal: true

require "rails_helper"

# The three layers of defence against an unusable selfie, and — just as
# important — the record of which one saved the request.
RSpec.describe "Skin diagnosis capture quality" do
  let(:account)  { Account.create!(name: "Aurora Atelier", slug: "aurora-#{SecureRandom.hex(3)}", a2a_key: "k#{SecureRandom.hex(4)}") }
  let(:consumer) { Consumer.create!(account: account, external_ref: "client_#{SecureRandom.hex(3)}") }

  def attested_capture
    SkinCapture.create!(
      account: account, consumer: consumer, source: "camera_kit", status: "validated",
      image_url: "https://example.com/selfie.jpg",
      attestation: { "passed" => true, "sdk" => "perfectcorp-camera-kit",
                     "checks" => { "face_detected" => true, "frontal" => true, "face_ratio" => 0.42 } }
    )
  end

  def raw_capture
    SkinCapture.create!(account: account, consumer: consumer, source: "url",
                        status: "unverified", image_url: "https://example.com/selfie.jpg")
  end

  def run(capture)
    Agentkit.with_context(Agentkit::Context.new(account: account)) do
      SkinDiagnosticAgent.new.call(consumer, capture: capture)
    end
  end

  describe "layer 2 — the strictness the request runs at" do
    it "keeps the strict default for a capture the Camera Kit already vetted" do
      capture = attested_capture
      expect_any_instance_of(YouCam::FakeClient)
        .to receive(:facial_color_tones)
        .with(hash_including(strictness: "high"))
        .and_return({ "undertone" => "warm", "seasonal_palette" => "autumn" })

      run(capture)
    end

    it "lets the client apply the operator's ladder for an unvetted URL" do
      capture = raw_capture
      expect_any_instance_of(YouCam::FakeClient)
        .to receive(:facial_color_tones)
        .with(hash_including(strictness: nil))
        .and_return({ "undertone" => "cool", "seasonal_palette" => "summer" })

      run(capture)
    end

    it "analyses bytes uploaded by a browser camera without a public URL" do
      capture = SkinCapture.new(
        account: account, consumer: consumer, source: "upload",
        status: "unverified", attestation: { "passed" => false }
      )
      capture.image.attach(
        io: StringIO.new("camera jpeg bytes"),
        filename: "selfie.jpg",
        content_type: "image/jpeg"
      )
      capture.save!

      profile = run(capture)

      expect(profile).to be_persisted
      expect(capture.reload.status).to eq("analysed")
    end
  end

  describe "when the engine rejects the face" do
    before do
      allow_any_instance_of(YouCam::FakeClient).to receive(:facial_color_tones)
        .and_raise(YouCam::FaceQualityError.new("error_face_angle_upward",
                                                reason: :face_angle_upward, strictness: "high"))
    end

    it "records the reason on the capture instead of losing it" do
      capture = raw_capture

      expect { run(capture) }.to raise_error(YouCam::FaceQualityError)

      capture.reload
      expect(capture.status).to eq("failed")
      expect(capture.failure_reason).to eq("face_angle_upward")
      expect(capture.failure_strictness).to eq("high")
    end

    it "measures how often each reason happens" do
      capture = raw_capture
      # Telemetry is a global store shared across examples, so `.last` only
      # means "this run's event" if nothing earlier is still in it. A sibling
      # example emitting the same probe with attested: true read as this one's
      # result until the gem's ActiveRecord backend was given an ORDER BY.
      Agentkit::Telemetry.reset!
      run(capture) rescue nil

      Agentkit::Telemetry.flush!
      event = Agentkit::Telemetry.events(name: "totallook.skin_tone.failed").last
      # Dims round-trip through JSONB in this app (telemetry.backends = [:db]),
      # so a Symbol comes back as a String.
      expect(event.dims[:reason].to_s).to eq("face_angle_upward")
      expect(event.dims[:attested]).to be(false)
    end

    # A photo the Camera Kit certified and the engine then refused means the two
    # disagree — that is a product signal, not a routine degrade.
    it "raises a HITL alert only when an attested capture is rejected" do
      run(attested_capture) rescue nil

      suggestion = Agentkit::HITL.pending.find { |s| s.suggestion_type == "capture_quality_mismatch" }
      expect(suggestion).not_to be_nil
      expect(suggestion.description).to include("face_angle_upward")
      expect(suggestion.payload["checks"]).to include("face_detected" => true)
    end

    it "stays quiet for an ordinary URL that simply had a bad angle" do
      run(raw_capture) rescue nil

      expect(Agentkit::HITL.pending.map(&:suggestion_type)).not_to include("capture_quality_mismatch")
    end
  end

  describe "layer 3 — the pipeline still degrades rather than failing" do
    it "returns a recommendation with no skin profile when the face is unusable" do
      Garment.create!(account: account, sku: "SKU-1", name: "Dress", category: "dress",
                      image_url: "https://example.com/d.jpg")
      allow_any_instance_of(YouCam::FakeClient).to receive(:facial_color_tones)
        .and_raise(YouCam::FaceQualityError.new("error_no_face_detected", reason: :no_face))
      allow_any_instance_of(GarmentSelectionAgent).to receive(:chat)
        .and_return({ sku: "SKU-1", reason: "versatile choice", confidence: 0.8 })
      allow_any_instance_of(RationaleAgent).to receive(:chat).and_return("A versatile pick.")

      recommendation = Agentkit.with_context(Agentkit::Context.new(account: account)) do
        TotalLookCoordinatorAgent.new(account: account).call(
          consumer: consumer, selfie_url: "https://example.com/bad.jpg",
          body_photo_url: "https://example.com/body.jpg"
        )
      end

      expect(recommendation).to be_persisted
      expect(recommendation.skin_profile).to be_nil
      expect(recommendation.rationale).to be_present
    end
  end
end

# Running out of units stops every shopper, not one. It is an operator problem
# and has to reach an operator.
RSpec.describe "When the YouCam account cannot run" do
  let(:account)  { Account.create!(name: "Aurora Atelier", slug: "aurora-#{SecureRandom.hex(3)}", a2a_key: "k#{SecureRandom.hex(4)}") }
  let(:consumer) { Consumer.create!(account: account, external_ref: "client_#{SecureRandom.hex(3)}") }

  let(:credit_error) do
    YouCam::AccountError.new("no units left", code: "CreditInsufficiency", status: 400)
  end

  def capture
    SkinCapture.create!(account: account, consumer: consumer, source: "url",
                        status: "unverified", image_url: "https://example.com/s.jpg")
  end

  def run(record)
    Agentkit.with_context(Agentkit::Context.new(account: account)) do
      SkinDiagnosticAgent.new.call(consumer, capture: record)
    end
  end

  before do
    allow_any_instance_of(YouCam::FakeClient).to receive(:facial_color_tones).and_raise(credit_error)
  end

  it "tells the operator what to do, in operator terms" do
    run(capture) rescue nil

    suggestion = Agentkit::HITL.pending.find { |s| s.suggestion_type == "youcam_account_error" }
    expect(suggestion).not_to be_nil
    expect(suggestion.description).to include("Top up")
    expect(suggestion.payload["reason"]).to eq("credit_exhausted")
  end

  # The photo is fine. Marking the capture failed would blame the shopper for
  # an empty balance, and would show them framing advice that cannot help.
  it "does not blame the capture" do
    record = capture
    run(record) rescue nil

    expect(record.reload.status).to eq("unverified")
    expect(record.failure_reason).to be_nil
  end

  it "does not raise the mismatch alert meant for face-quality disagreements" do
    run(capture) rescue nil

    expect(Agentkit::HITL.pending.map(&:suggestion_type)).not_to include("capture_quality_mismatch")
  end

  # One row per day, not one per request: this fires on every call until
  # somebody tops up the account.
  it "does not flood the inbox while the balance stays empty" do
    3.times { run(capture) rescue nil }

    alerts = Agentkit::HITL.pending.select { |s| s.suggestion_type == "youcam_account_error" }
    expect(alerts.size).to eq(1)
  end

  # The shopper still gets an outfit. Losing the palette is a degrade, not an
  # outage.
  it "still returns a recommendation without the skin profile" do
    Garment.create!(account: account, sku: "SKU-1", name: "Dress", category: "dress",
                    image_url: "https://example.com/d.jpg")
    allow_any_instance_of(GarmentSelectionAgent).to receive(:chat)
      .and_return({ sku: "SKU-1", reason: "versatile", confidence: 0.8 })
    allow_any_instance_of(RationaleAgent).to receive(:chat).and_return("A versatile pick.")

    recommendation = Agentkit.with_context(Agentkit::Context.new(account: account)) do
      TotalLookCoordinatorAgent.new(account: account).call(
        consumer: consumer, selfie_url: "https://example.com/s.jpg",
        body_photo_url: "https://example.com/b.jpg"
      )
    end

    expect(recommendation).to be_persisted
    expect(recommendation.skin_profile).to be_nil
  end
end
