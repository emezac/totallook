# frozen_string_literal: true

require "rails_helper"

RSpec.describe YouCam::FaceQuality do
  # These are the five codes the vendor documents. An earlier version of this
  # file asserted on codes invented from a comment in our own codebase and
  # matched none of them, so every real rejection fell through unclassified.
  describe "classifying engine errors" do
    {
      "error_src_face_too_small"    => :face_too_small,
      "error_src_face_out_of_bound" => :face_out_of_bound,
      "error_lighting_dark"         => :lighting_dark,
      "error_below_min_image_size"  => :image_too_small,
      "error_exceed_max_image_size" => :image_too_large
    }.each do |code, reason|
      it "recognises #{code}" do
        expect(described_class.classify(code)).to eq(reason)
        expect(described_class.classify("task abc failed: #{code}")).to eq(reason)
      end
    end

    # None of the documented failures describe the head's orientation, so
    # relaxing face_angle_strictness_level cannot rescue any of them: a face
    # filling too little of the frame is still too small at `flexible`.
    it "does not offer to retry a photo that simply needs retaking" do
      %i[face_too_small face_out_of_bound lighting_dark image_too_small image_too_large].each do |reason|
        expect(described_class.retryable?(reason)).to be(false), "#{reason} should not be retryable"
      end
    end

    # The strictness ladder exists for the Facial Color Tones engine's angle
    # rejection, which has no published code — hence a pattern, and hence the
    # one family that IS worth re-running at a looser level.
    it "recognises an angle rejection and offers to retry it" do
      expect(described_class.classify("error_face_angle_too_large")).to eq(:face_angle)
      expect(described_class.classify("face_not_frontal")).to eq(:face_angle)
      expect(described_class.retryable?(:face_angle)).to be(true)
    end

    it "returns nil for errors that have nothing to do with the face" do
      expect(described_class.classify("YOUCAM_API is not set")).to be_nil
      expect(described_class.classify("request timeout")).to be_nil
    end

    it "quotes the documented threshold back to the shopper" do
      expect(described_class.guidance_for(:face_too_small)).to include("60%")
      expect(described_class.guidance_for(:face_angle)).to include("de frente")
      expect(described_class.guidance_for(:lighting_dark)).to include("iluminado")
    end
  end

  # "The width of the face needs to be greater than 60% of the width of the
  # image", and the SHORT side must clear 480px (SD) or 1080px (HD).
  describe "the documented frame requirements" do
    it "measures the face against the image WIDTH, not the long side" do
      expect(described_class.frame_acceptable?(width: 1000, height: 1400, face_width: 650)).to be(true)
      expect(described_class.frame_acceptable?(width: 1000, height: 1400, face_width: 400)).to be(false)
    end

    it "rejects a frame whose short side is below the tier floor" do
      expect(described_class.frame_acceptable?(width: 400, height: 4000)).to be(false)
      expect(described_class.frame_acceptable?(width: 480, height: 640)).to be(true)
      expect(described_class.frame_acceptable?(width: 480, height: 640, tier: :hd)).to be(false)
      expect(described_class.frame_acceptable?(width: 1080, height: 1920, tier: :hd)).to be(true)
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

# The Camera Kit and the analysis engine now speak one vocabulary. That is what
# makes "the SDK approved it and the engine refused it" a comparable pair rather
# than two unrelated error strings.
RSpec.describe "#{YouCam::FaceQuality} capture-time verdicts" do
  # The shape read from the shipped SDK bundle.
  def checks(**overrides)
    { "hasFace" => true, "area" => "good", "frontal" => "good",
      "lighting" => "good", "nakedeye" => "good", "faceangle" => "good" }.merge(overrides)
  end

  it "reports nothing when the SDK was satisfied on every dimension" do
    expect(YouCam::FaceQuality.issues_from_checks(checks)).to be_empty
  end

  it "translates the SDK's own values into engine reason codes" do
    expect(YouCam::FaceQuality.issues_from_checks(checks("area" => "toosmall")))
      .to eq([:face_too_small])
    expect(YouCam::FaceQuality.issues_from_checks(checks("area" => "outofboundary")))
      .to eq([:face_out_of_bound])
    expect(YouCam::FaceQuality.issues_from_checks(checks("frontal" => "notgood")))
      .to eq([:face_angle])
    expect(YouCam::FaceQuality.issues_from_checks(checks("faceangle" => "notgood")))
      .to eq([:face_angle])
  end

  it "accepts the middle value of the three-point lighting scale" do
    expect(YouCam::FaceQuality.issues_from_checks(checks("lighting" => "ok"))).to be_empty
    expect(YouCam::FaceQuality.issues_from_checks(checks("lighting" => "notgood"))).to eq([:lighting_dark])
  end

  it "short-circuits when the SDK saw no face at all" do
    expect(YouCam::FaceQuality.issues_from_checks(checks("hasFace" => false, "area" => "toosmall")))
      .to eq([:no_face])
  end

  it "collects every dimension that failed" do
    issues = YouCam::FaceQuality.issues_from_checks(checks("area" => "toosmall", "frontal" => "notgood"))
    expect(issues).to contain_exactly(:face_too_small, :face_angle)
  end

  describe "disagreement between capture and analysis" do
    it "is a mismatch when the SDK saw nothing wrong but the engine rejected it" do
      expect(YouCam::FaceQuality.mismatch?(checks, :face_angle)).to be(true)
    end

    it "is not a mismatch when the SDK had already flagged the same family" do
      expect(YouCam::FaceQuality.mismatch?(checks("faceangle" => "notgood"), :face_angle)).to be(false)
    end

    it "is never a mismatch when the engine accepted the photo" do
      expect(YouCam::FaceQuality.mismatch?(checks("area" => "toosmall"), nil)).to be(false)
    end
  end
end

# Regression: a failure that is not about the face must keep its own identity.
# Observed against the live engine — a blank image comes back as
# "unknown_internal_error", and wrapping that as a face problem would have the
# UI tell a shopper to look at the camera when the fault is ours.
RSpec.describe "Non-face failures", type: :model do
  it "does not classify engine or transport errors as face quality" do
    ["YouCam skin-tone-analysis task abc failed: unknown_internal_error",
     "YouCam request timeout on /s2s/v2.0/task/skin-tone-analysis",
     "YOUCAM_API is not set",
     "Upload to pre-signed URL failed (403)"].each do |message|
      expect(YouCam::FaceQuality.classify(message)).to be_nil,
        "expected #{message.inspect} not to be classified as a face problem"
    end
  end
end
