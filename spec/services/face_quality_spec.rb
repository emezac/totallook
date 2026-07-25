# frozen_string_literal: true

require "rails_helper"

RSpec.describe YouCam::FaceQuality do
  describe "classifying engine errors" do
    it "recognises the angle/position family as retryable" do
      expect(described_class.classify("error_face_position_too_small")).to eq(:face_too_small)
      expect(described_class.classify("YouCam task failed: error_face_angle_too_large")).to eq(:face_angle)
      expect(described_class.classify("error_face_not_frontal")).to eq(:not_frontal)

      expect(described_class.retryable?(:face_angle)).to be(true)
      expect(described_class.retryable?(:face_too_small)).to be(true)
    end

    it "treats a missing or unreadable face as fatal, not worth relaxing" do
      expect(described_class.classify("error_no_face_detected")).to eq(:no_face)
      expect(described_class.classify("error_multiple_faces")).to eq(:multiple_faces)

      # Loosening the angle check cannot rescue a photo with no face in it.
      expect(described_class.retryable?(:no_face)).to be(false)
      expect(described_class.retryable?(:multiple_faces)).to be(false)
    end

    it "returns nil for errors that have nothing to do with the face" do
      expect(described_class.classify("YOUCAM_API is not set")).to be_nil
      expect(described_class.classify("request timeout")).to be_nil
    end

    it "offers guidance a shopper can act on" do
      expect(described_class.guidance_for(:face_angle)).to include("de frente")
      expect(described_class.guidance_for(:face_too_small)).to include("Acercá")
    end
  end

  describe "the strictness ladder" do
    it "does not relax anything unless a floor is configured" do
      expect(described_class.ladder(from: "high")).to eq(%w[high])
    end

    it "walks from the configured level down to the floor" do
      expect(described_class.ladder(from: "high", floor: "low")).to eq(%w[high medium low])
      expect(described_class.ladder(from: "strict", floor: "flexible"))
        .to eq(%w[strict high medium low flexible])
    end

    it "never climbs back towards stricter levels" do
      expect(described_class.ladder(from: "low", floor: "strict")).to eq(%w[low])
    end

    it "falls back to the documented default for an unknown level" do
      expect(described_class.normalize("nonsense")).to eq("high")
      expect(described_class.ladder(from: nil)).to eq(%w[high])
    end

    it "reads the operator's configuration" do
      ClimateControl.modify(SKIN_TONE_STRICTNESS: "high", SKIN_TONE_STRICTNESS_FLOOR: "low") do
        expect(described_class.configured_ladder).to eq(%w[high medium low])
      end
    end
  end
end

RSpec.describe SkinCapture do
  let(:account) { Account.create!(name: "Zara Chic", slug: "zara-#{SecureRandom.hex(3)}", a2a_key: "k#{SecureRandom.hex(4)}") }

  it "only counts as attested when the SDK actually passed it" do
    attested = described_class.create!(account: account, source: "camera_kit", status: "validated",
                                       image_url: "https://e.com/s.jpg",
                                       attestation: { "passed" => true, "sdk" => "perfectcorp-camera-kit" })
    claimed  = described_class.create!(account: account, source: "camera_kit", status: "unverified",
                                       image_url: "https://e.com/s.jpg",
                                       attestation: { "passed" => false })
    plain    = described_class.create!(account: account, source: "url", status: "unverified",
                                       image_url: "https://e.com/s.jpg")

    expect(attested).to be_attested
    expect(claimed).not_to be_attested
    expect(plain).not_to be_attested
  end

  it "requires an image, by URL or attachment" do
    capture = described_class.new(account: account, source: "upload", status: "unverified")
    expect(capture).not_to be_valid
    expect(capture.errors.full_messages.to_sentence).to include("image")
  end
end
