# frozen_string_literal: true

require "rails_helper"

RSpec.describe YouCam::TryOnFailure do
  # The reason this lives apart from FaceQuality. Both engines publish a code
  # called error_pose and it does not mean the same thing, so one shared table
  # would have made the collision invisible.
  describe "the error_pose collision" do
    it "means the head for the tone engine, and is worth relaxing" do
      reason = YouCam::FaceQuality.classify("error_pose")
      expect(reason).to eq(:face_angle)
      expect(YouCam::FaceQuality.retryable?(reason)).to be(true)
    end

    it "means the body for cloth-v3, with nothing to relax" do
      reason = described_class.classify("error_pose")
      expect(reason).to eq(:body_pose_undetected)
      expect(described_class.guidance_for(reason)).to include("de pie")
      # Not a word about chins or camera angles.
      expect(described_class.guidance_for(reason)).not_to match(/barbilla|inclin/i)
    end

    # Same code, different thresholds: 320px for tone, 128px here.
    it "does not share thresholds either" do
      expect(YouCam::FaceQuality.spec_for("skin-tone-analysis")[:min_side]).to eq(320)
      expect(YouCam::FaceQuality.spec_for("cloth-v3")[:min_long_side]).to eq(128)
    end
  end

  describe "classification" do
    {
      "error_pose"                  => :body_pose_undetected,
      "error_invalid_src"           => :source_not_usable,
      "error_invalid_ref"           => :garment_image_invalid,
      "error_apply_region_mismatch" => :garment_region_mismatch,
      "error_below_min_image_size"  => :image_too_small,
      "exceed_max_filesize"         => :image_too_large,
      "error_nsfw_content_detected" => :content_rejected,
      "error_editing_failed"        => :edit_ineffective,
      "error_download_image"        => :image_unreachable
    }.each do |code, reason|
      it "recognises #{code}" do
        expect(described_class.classify(code)).to eq(reason)
        expect(described_class.guidance_for(reason)).to be_present
      end
    end

    it "leaves what is ours or theirs alone" do
      %w[invalid_parameter unknown_internal_error].each do |code|
        expect(described_class.classify(code)).to be_nil
      end
    end
  end

  # Who can act decides who gets told. A shopper cannot fix a catalogue photo.
  describe "whose problem it is" do
    it "sends garment and delivery problems to the operator" do
      %i[garment_image_invalid garment_region_mismatch image_unreachable].each do |reason|
        expect(described_class.operator?(reason)).to be(true), "#{reason} is the store's"
        expect(described_class.shopper?(reason)).to be(false)
      end
    end

    it "keeps photo problems with the shopper" do
      %i[body_pose_undetected source_not_usable image_too_small].each do |reason|
        expect(described_class.operator?(reason)).to be(false)
        expect(described_class.guidance_for(reason)).to be_present
      end
    end

    it "explains a region mismatch in terms the store can act on" do
      guidance = described_class.guidance_for(:garment_region_mismatch)
      expect(guidance).to include("categoría")
      # Nothing here asks the shopper to do anything.
      expect(guidance).not_to match(/tu foto|selfie/i)
    end
  end
end

RSpec.describe YouCam::RealClient, "try-on failures" do
  around { |example| ClimateControl.modify(YOUCAM_API: "k") { example.run } }

  subject(:client) { described_class.new }

  def try_on_raising(message)
    allow(client).to receive(:run_task).and_raise(YouCam::ApiError, message)
    client.try_on(category: "cloth", person_image_url: "https://e.com/p.jpg",
                  garment_image_url: "https://e.com/g.jpg")
  end

  it "turns a documented failure into a TryOnError carrying its remedy" do
    expect { try_on_raising("cloth-v3 task abc failed: error_invalid_ref") }
      .to raise_error(YouCam::TryOnError) { |e|
        expect(e.reason).to eq(:garment_image_invalid)
        expect(e).to be_operator
        expect(e.category).to eq("cloth")
      }
  end

  # The mistake this whole taxonomy exists to prevent: answering an engine
  # fault with advice about the shopper's photo.
  it "leaves an internal failure as a plain API error" do
    expect { try_on_raising("cloth-v3 task abc failed: unknown_internal_error") }
      .to raise_error(YouCam::ApiError) { |e| expect(e).not_to be_a(YouCam::TryOnError) }
  end

  it "does not reclassify an empty account as a try-on problem" do
    allow(client).to receive(:run_task)
      .and_raise(YouCam::AccountError.new("no units", code: "CreditInsufficiency", status: 400))

    expect {
      client.try_on(category: "cloth", person_image_url: "https://e.com/p.jpg",
                    garment_image_url: "https://e.com/g.jpg")
    }.to raise_error(YouCam::AccountError)
  end
end
