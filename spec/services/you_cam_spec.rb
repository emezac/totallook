# frozen_string_literal: true

require "rails_helper"

RSpec.describe YouCam do
  describe ".client" do
    it "instantiates FakeClient by default in development/test when YOUCAM_MODE is fake" do
      ClimateControl.modify YOUCAM_MODE: "fake" do
        expect(YouCam.client).to be_a(YouCam::FakeClient)
      end
    end

    it "instantiates RealClient when YOUCAM_MODE is real" do
      ClimateControl.modify YOUCAM_MODE: "real" do
        expect(YouCam.client).to be_a(YouCam::RealClient)
      end
    end
  end

  describe YouCam::FakeClient do
    let(:client) { described_class.new }

    it "returns facial color tones payload with the measured colours the real API reports" do
      res = client.facial_color_tones(image_url: "https://example.com/selfie.jpg")
      expect(res).to include("undertone", "seasonal_palette", "skin_color", "eye_color_name")
    end

    it "derives the undertone from the measured skin colour rather than inventing it" do
      res = client.facial_color_tones(image_url: "https://example.com/selfie.jpg")
      expect(res["undertone"]).to eq(YouCam::ColorTheory.profile(res["skin_color"])["undertone"])
    end

    it "returns apparel vto payload" do
      res = client.apparel_vto(person_image_url: "https://example.com/body.jpg", garment_image_url: "https://example.com/dress.jpg")
      expect(res).to include("try_on_image_url", "fit_confidence")
    end

    it "returns skin analysis payload matching the real client's shape" do
      res = client.skin_analysis(image_url: "https://example.com/selfie.jpg")
      expect(res).to include("concerns", "scores")
      expect(res["scores"].keys).to match_array(YouCam::RealClient::SKIN_ACTIONS)
    end
  end
end
