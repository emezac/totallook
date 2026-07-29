# frozen_string_literal: true

require "rails_helper"

RSpec.describe YouCam::FaceQuality do
  # Two engines, two families. Getting this wrong has bitten twice: first by
  # inventing codes, then by adopting the Skin Analysis family for a client that
  # mostly talks to Facial Color Tones.
  describe "Facial Color Tones — the engine the styling pipeline depends on" do
    # All eleven documented codes. The list is exhaustive on purpose: an
    # unclassified code degrades to "something went wrong", which is exactly the
    # outcome this class exists to avoid.
    {
      "error_below_min_image_size"          => :image_too_small,
      "error_face_position_invalid"         => :face_position_invalid,
      "error_face_position_too_small"       => :face_too_small,
      "error_face_position_out_of_boundary" => :face_out_of_bound,
      "error_face_not_forward_facing"       => :not_forward_facing,
      "error_face_angle_upward"             => :face_angle_upward,
      "error_face_angle_downward"           => :face_angle_downward,
      "error_face_angle_leftward"           => :face_angle_leftward,
      "error_face_angle_rightward"          => :face_angle_rightward,
      "error_face_angle_left_tilt"          => :face_tilt_left,
      "error_face_angle_right_tilt"         => :face_tilt_right
    }.each do |code, reason|
      it "recognises #{code}" do
        expect(described_class.classify(code)).to eq(reason)
        expect(described_class.classify("task abc failed: #{code}")).to eq(reason)
      end
    end

    # Longest-first matching, or error_face_position_invalid's prefix would
    # swallow error_face_position_too_small.
    it "does not let a shorter code shadow a longer one" do
      expect(described_class.classify("error_face_position_too_small")).to eq(:face_too_small)
    end

    # This is what face_angle_strictness_level governs, so these are the ones
    # worth re-running at a looser level.
    it "offers to retry only the orientation family" do
      (described_class::ANGLE_REASONS + [:face_angle]).each do |reason|
        expect(described_class.retryable?(reason)).to be(true), "#{reason} should be retryable"
      end
      %i[face_too_small image_too_small image_too_large lighting_dark].each do |reason|
        expect(described_class.retryable?(reason)).to be(false), "#{reason} should not be retryable"
      end
    end
  end

  describe "Skin Analysis — the other endpoint, same client" do
    {
      "error_src_face_too_small"    => :face_too_small,
      "error_src_face_out_of_bound" => :face_out_of_bound,
      "error_lighting_dark"         => :lighting_dark,
      "error_exceed_max_image_size" => :image_too_large
    }.each do |code, reason|
      it "recognises #{code}" do
        expect(described_class.classify(code)).to eq(reason)
      end
    end
  end

  describe "failures that are not about the face" do
    it "returns nil so they keep their own identity" do
      ["unknown_internal_error", "YOUCAM_API is not set", "request timeout"].each do |message|
        expect(described_class.classify(message)).to be_nil
      end
    end
  end

  # The whole point of keeping the six angle codes distinct: the engine already
  # knows WHICH WAY the head is turned, so the shopper gets a correction rather
  # than "try again".
  describe "guidance" do
    it "quotes the documented threshold back to the shopper" do
      expect(described_class.guidance_for(:face_too_small)).to include("60%")
      expect(described_class.guidance_for(:not_forward_facing)).to include("directamente")
    end

    it "tells the shopper which way to move, per direction" do
      expect(described_class.guidance_for(:face_angle_upward)).to include("Bajá")
      expect(described_class.guidance_for(:face_angle_downward)).to include("Subí")
      expect(described_class.guidance_for(:face_angle_leftward)).to include("derecha")
      expect(described_class.guidance_for(:face_angle_rightward)).to include("izquierda")
    end

    it "gives every documented code a correction to show" do
      described_class::ERROR_CODES.each_value do |reason|
        expect(described_class.guidance_for(reason)).to be_present, "#{reason} has no guidance"
      end
    end

    # Opposite codes must not share wording, or the advice sends the shopper the
    # wrong way half the time.
    it "does not give opposite directions the same advice" do
      [%i[face_angle_upward face_angle_downward],
       %i[face_angle_leftward face_angle_rightward],
       %i[face_tilt_left face_tilt_right]].each do |a, b|
        expect(described_class.guidance_for(a)).not_to eq(described_class.guidance_for(b))
      end
    end
  end

  # The two engines have genuinely different file rules, and the tone one — the
  # engine the styling pipeline needs — does NOT take PNG.
  describe "file specs, per endpoint" do
    it "accepts JPEG for tone analysis and refuses PNG" do
      expect(described_class.format_supported?("image/jpeg")).to be(true)
      expect(described_class.format_supported?("image/png")).to be(false)
      expect(described_class.format_supported?("image/png", feature: "skin-analysis")).to be(true)
    end

    it "applies each engine's own minimum" do
      # Tone accepts far smaller images than Skin Analysis.
      expect(described_class.frame_acceptable?(width: 360, height: 480, face_width: 250)).to be(true)
      expect(described_class.frame_acceptable?(width: 360, height: 480, face_width: 250,
                                               feature: "skin-analysis")).to be(false)
      expect(described_class.frame_acceptable?(width: 300, height: 400)).to be(false)
    end

    it "measures the face against the image WIDTH" do
      expect(described_class.frame_acceptable?(width: 1000, height: 1400, face_width: 650)).to be(true)
      expect(described_class.frame_acceptable?(width: 1000, height: 1400, face_width: 400)).to be(false)
    end

    it "rejects a frame longer than the documented maximum" do
      expect(described_class.frame_acceptable?(width: 5000, height: 6000, face_width: 4000)).to be(false)
    end

    # Only the tone engine caps the long side. Skin Analysis states there is no
    # limit and resizes anything over 2560 itself, so refusing a tall photo
    # locally would reject one the API would have accepted.
    it "does not invent a long-side ceiling for skin analysis" do
      %w[skin-analysis skin-analysis-hd].each do |feature|
        expect(described_class.spec_for(feature)[:max_long_side]).to be_nil
        expect(described_class.frame_acceptable?(width: 1200, height: 6000, face_width: 900,
                                                feature: feature)).to be(true)
      end
      expect(described_class.spec_for("skin-tone-analysis")[:max_long_side]).to eq(4096)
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
  let(:account) { Account.create!(name: "Aurora Atelier", slug: "aurora-#{SecureRandom.hex(3)}", a2a_key: "k#{SecureRandom.hex(4)}") }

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
      .to eq([:not_forward_facing])
    expect(YouCam::FaceQuality.issues_from_checks(checks("faceangle" => "notgood")))
      .to eq([:face_angle])
  end

  it "accepts the middle value of the three-point lighting scale" do
    expect(YouCam::FaceQuality.issues_from_checks(checks("lighting" => "ok"))).to be_empty
    expect(YouCam::FaceQuality.issues_from_checks(checks("lighting" => "notgood"))).to eq([:lighting_dark])
  end

  # The documented event payload spells the distance field `position`; the
  # SDK's own example and the shipped bundle spell it `area`. Reading only one
  # would let a failed check pass as an absent key.
  it "reads either spelling of the distance field" do
    expect(YouCam::FaceQuality.issues_from_checks(checks.except("area").merge("position" => "toosmall")))
      .to eq([:face_too_small])
  end

  it "short-circuits when the SDK saw no face at all" do
    expect(YouCam::FaceQuality.issues_from_checks(checks("hasFace" => false, "area" => "toosmall")))
      .to eq([:no_face])
  end

  it "collects every dimension that failed" do
    issues = YouCam::FaceQuality.issues_from_checks(checks("area" => "toosmall", "frontal" => "notgood"))
    expect(issues).to contain_exactly(:face_too_small, :not_forward_facing)
  end

  describe "disagreement between capture and analysis" do
    it "is a mismatch when the SDK saw nothing wrong but the engine rejected it" do
      expect(YouCam::FaceQuality.mismatch?(checks, :face_angle)).to be(true)
    end

    it "is not a mismatch when the SDK had already flagged the same family" do
      expect(YouCam::FaceQuality.mismatch?(checks("faceangle" => "notgood"), :face_angle)).to be(false)
      # The Kit cannot name a direction; the engine can. Still the same family.
      expect(YouCam::FaceQuality.mismatch?(checks("faceangle" => "notgood"), :face_angle_upward)).to be(false)
      expect(YouCam::FaceQuality.mismatch?(checks("frontal" => "notgood"), :face_tilt_right)).to be(false)
    end

    # Complaining about something else is not agreement. Our capture gate still
    # released a photo this engine refuses for a reason it never checked.
    it "is a mismatch when the SDK objected to an unrelated dimension" do
      expect(YouCam::FaceQuality.mismatch?(checks("lighting" => "notgood"), :face_angle_leftward)).to be(true)
      expect(YouCam::FaceQuality.mismatch?(checks("faceangle" => "notgood"), :face_too_small)).to be(true)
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

# The documented traps of the File API, checked before a unit is spent.
RSpec.describe YouCam::RealClient, "pre-flight checks" do
  # The key is read from the environment by the constructor.
  around { |example| ClimateControl.modify(YOUCAM_API: "test-key") { example.run } }

  subject(:client) { described_class.new }

  # "Supported Formats: jpg/jpeg" for AI Facial Color Tones Analyzer. Finding
  # this out from the engine costs a download, a registration and an upload.
  it "refuses a PNG for tone analysis without calling the API" do
    allow(client).to receive(:download).and_return(["\x89PNG".b, "image/png"])
    expect(client).not_to receive(:post_json)

    expect { client.facial_color_tones(image_url: "https://example.com/s.png") }
      .to raise_error(YouCam::FaceQualityError) { |e|
        expect(e.reason).to eq(:unsupported_format)
        expect(e.guidance).to include("JPG")
      }
  end

  it "still accepts a JPEG for tone analysis" do
    allow(client).to receive(:download).and_return(["jpeg-bytes".b, "image/jpeg"])
    allow(client).to receive(:post_json).and_raise(YouCam::ApiError, "stop here")

    expect { client.facial_color_tones(image_url: "https://example.com/s.jpg") }
      .to raise_error(YouCam::ApiError, /stop here/)
  end

  # "< 10MB" — reported as something the shopper can act on.
  it "reports an oversized image as a face-quality reason" do
    allow(client).to receive(:download)
      .and_raise(YouCam::FaceQualityError.new("too big", reason: :image_too_large))

    expect { client.facial_color_tones(image_url: "https://example.com/huge.jpg") }
      .to raise_error(YouCam::FaceQualityError) { |e| expect(e.reason).to eq(:image_too_large) }
  end
end

# The one number where capture time and analysis time have to agree.
RSpec.describe "#{YouCam::FaceQuality} capture presets vs the engine floor" do
  # The engine wants the face over 60% of the image width. The Camera Kit's
  # DEFAULT preset allows 55% — so shipping the default guarantees photos the
  # Kit approves and the engine refuses, with nothing the shopper can do about
  # it.
  it "flags the SDK default as unable to satisfy the engine" do
    expect(YouCam::FaceQuality.preset_below_engine_floor?("relaxed")).to be(true)
  end

  it "clears the engine floor at the level we actually configure" do
    expect(YouCam::FaceQuality.preset_below_engine_floor?("moderate")).to be(false)
    expect(YouCam::FaceQuality.preset_below_engine_floor?("strict")).to be(false)
    expect(YouCam::FaceQuality::RECOMMENDED_QUALITY_LEVEL).to eq("moderate")
  end

  it "is the loosest preset that does clear it" do
    presets = YouCam::FaceQuality::QUALITY_PRESETS
    loosest = presets.reject { |level, _| YouCam::FaceQuality.preset_below_engine_floor?(level) }
                     .min_by { |_, ratio| ratio }
    expect(loosest.first).to eq(YouCam::FaceQuality::RECOMMENDED_QUALITY_LEVEL)
  end
end

# "Execution time is not guaranteed" and results are retained for 24 hours, so
# the polling schedule is bounded by a deadline rather than an attempt count —
# a task abandoned early still consumes units on success.
RSpec.describe YouCam::RealClient, "polling schedule" do
  around { |example| ClimateControl.modify(YOUCAM_API: "test-key") { example.run } }

  subject(:client) { described_class.new }

  def interval(attempt) = client.send(:poll_interval, attempt)

  it "stays responsive for the first attempts" do
    expect(interval(0)).to eq(2)
    expect(interval(9)).to eq(2)
  end

  it "backs off instead of hammering a slow engine" do
    expect(interval(10)).to be > 2
    expect(interval(20)).to eq(described_class::POLL_MAX_INTERVAL)
  end

  it "never waits longer than the documented ceiling" do
    expect((0..50).map { |i| interval(i) }.max).to eq(described_class::POLL_MAX_INTERVAL)
  end

  # The old fixed schedule gave up at 60s.
  it "allows far more time than the fixed schedule it replaced" do
    expect(described_class::POLL_DEADLINE_SECONDS).to be >= 300
  end
end

# Each engine publishes its own rules, and they differ. Applying one endpoint's
# rules to another rejects images the API would have accepted.
RSpec.describe "#{YouCam::FaceQuality} rules for endpoints we have not documented" do
  # The fallback used to be the tone spec — the narrowest of them all, jpg
  # only. Virtual try-on accepts PNG, so a PNG garment would have been refused
  # by a rule that was never its own.
  it "does not apply the tone engine's jpg-only rule to virtual try-on" do
    expect(YouCam::FaceQuality.format_supported?("image/png", feature: "cloth-v3")).to be(true)
    expect(YouCam::FaceQuality.format_supported?("image/png", feature: "2d-vto/bracelet")).to be(true)
  end

  it "still enforces the rules it does have" do
    expect(YouCam::FaceQuality.format_supported?("image/png")).to be(false)
    expect(YouCam::FaceQuality.format_supported?("image/png", feature: "skin-analysis")).to be(true)
  end

  it "refuses nothing on a frame it has no minimum for" do
    expect(YouCam::FaceQuality.frame_acceptable?(width: 200, height: 200, feature: "cloth-v3")).to be(true)
    expect(YouCam::FaceQuality.frame_acceptable?(width: 200, height: 200)).to be(false)
  end

  # Documented for the bracelet endpoint and worth keeping once it is known.
  it "keeps the try-on ceiling it does have" do
    expect(YouCam::FaceQuality.frame_acceptable?(width: 5000, height: 6000,
                                                 feature: "2d-vto/bracelet")).to be(false)
  end
end

# Virtual try-on publishes a third family, in a different naming convention
# entirely: RUNTIME_ERROR, PHOTO_DETECTION_FAIL, PHOTO_CHECK_INVALID…
#
# They must not be read as face quality. "OBJECT_DETECTION_FAIL" means the
# GARMENT was not found, and answering it with "look straight at the camera"
# would send the shopper after the wrong problem entirely.
RSpec.describe "#{YouCam::FaceQuality} virtual try-on failures" do
  %w[RUNTIME_ERROR PHOTO_DETECTION_FAIL OBJECT_DETECTION_FAIL
     PHOTO_CHECK_INVALID INPUT_ERROR INPUT_MAIN_IMAGE_EMPTY].each do |code|
    it "leaves #{code} to the try-on path" do
      expect(YouCam::FaceQuality.classify(code)).to be_nil
      expect(YouCam::FaceQuality.classify("task xyz failed: #{code}")).to be_nil
    end
  end
end

# The engine's own failure enum, which only the published OpenAPI bundle lists
# — none of the prose pages mention it.
RSpec.describe "#{YouCam::FaceQuality} engine failures" do
  # These are the shopper's to fix.
  {
    "error_no_face"      => :no_face,
    "error_pose"         => :face_angle,
    "error_face_parsing" => :face_not_parsable,
    "exceed_max_filesize" => :image_too_large,
    "error_decode_image" => :unsupported_format
  }.each do |code, reason|
    it "recognises #{code}" do
      expect(YouCam::FaceQuality.classify(code)).to eq(reason)
      expect(YouCam::FaceQuality.guidance_for(reason)).to be_present
    end
  end

  # error_pose IS the head's orientation, which is exactly what
  # face_angle_strictness_level relaxes — so it is worth another attempt, and
  # nothing else in this family is.
  it "retries the pose and nothing else" do
    expect(YouCam::FaceQuality.retryable?(YouCam::FaceQuality.classify("error_pose"))).to be(true)
    %w[error_no_face error_face_parsing exceed_max_filesize].each do |code|
      expect(YouCam::FaceQuality.retryable?(YouCam::FaceQuality.classify(code))).to be(false)
    end
  end

  it "keeps a content rejection out of the framing advice" do
    reason = YouCam::FaceQuality.classify("error_nsfw_content_detected")
    expect(reason).to eq(:content_rejected)
    expect(YouCam::FaceQuality.retryable?(reason)).to be(false)
    expect(YouCam::FaceQuality.guidance_for(reason)).not_to match(/cámara|barbilla|ángulo/i)
  end

  # Ours or theirs, not the shopper's. An expired image URL is not something a
  # better selfie fixes, and saying so would send them after the wrong thing.
  it "leaves infrastructure failures unclassified" do
    %w[error_download_image error_download_mask error_decode_mask error_inference
       error_upload invalid_parameter unknown_internal_error].each do |code|
      expect(YouCam::FaceQuality.classify(code)).to be_nil, "#{code} should stay unclassified"
    end
  end
end

# The task envelope carries the failure in either of two fields.
RSpec.describe YouCam::RealClient, "reading a failed task" do
  around { |example| ClimateControl.modify(YOUCAM_API: "k") { example.run } }

  subject(:client) { described_class.new }

  def reason(data) = client.send(:error_reason, data)

  it "reads the code from error_message when error is null" do
    expect(reason({ "error" => nil, "error_message" => "error_pose" })).to eq("error_pose")
  end

  it "still prefers error when it is set" do
    expect(reason({ "error" => "error_no_face", "error_message" => "something else" }))
      .to eq("error_no_face")
  end

  it "digs into a structured error" do
    expect(reason({ "error" => { "error_code" => "error_pose" } })).to eq("error_pose")
  end

  it "says so plainly when the envelope carries nothing" do
    expect(reason({ "task_status" => "error" })).to eq("unknown error")
  end

  # The point of all of it: a code buried in error_message still reaches the
  # shopper as advice rather than as a blank failure.
  it "lets guidance survive the round trip" do
    expect(YouCam::FaceQuality.classify(reason({ "error_message" => "error_pose" })))
      .to eq(:face_angle)
  end
end
