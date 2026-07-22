# frozen_string_literal: true

require "rails_helper"

RSpec.describe YouCam::ColorTheory do
  KNOWN_PALETTES = ["Light Spring", "Warm Autumn", "Soft Summer", "Cool Winter"].freeze

  describe ".lab" do
    it "converts sRGB to CIE L*a*b* against the D65 white point" do
      l, a, b = described_class.lab("#ffffff")

      expect(l).to be_within(0.5).of(100)
      expect(a).to be_within(0.5).of(0)
      expect(b).to be_within(0.5).of(0)
    end

    it "returns nil for a malformed hex" do
      expect(described_class.lab("not-a-colour")).to be_nil
    end
  end

  describe ".profile" do
    it "reads a golden skin tone as warm" do
      expect(described_class.profile("#e8b98f")["undertone"]).to eq("warm")
    end

    it "reads a pink skin tone as cool" do
      expect(described_class.profile("#e8b9c4")["undertone"]).to eq("cool")
    end

    it "reports a lighter tone with a higher ITA than a deeper one" do
      light = described_class.profile("#f4d9c8")["ita_degrees"]
      deep  = described_class.profile("#4d2f1c")["ita_degrees"]

      expect(light).to be > deep
    end

    it "assigns a seasonal palette the rest of the app understands" do
      %w[#f4d9c8 #e8b98f #b9947c #4d2f1c #e8b9c4].each do |hex|
        expect(KNOWN_PALETTES).to include(described_class.profile(hex)["seasonal_palette"])
      end
    end

    it "returns an empty hash when there is no measurable colour" do
      expect(described_class.profile(nil)).to eq({})
    end
  end

  describe ".depth" do
    it "bands ITA into the standard skin depth classes" do
      expect(described_class.depth(60)).to eq("very_light")
      expect(described_class.depth(45)).to eq("light")
      expect(described_class.depth(35)).to eq("intermediate")
      expect(described_class.depth(20)).to eq("tan")
      expect(described_class.depth(0)).to eq("brown")
      expect(described_class.depth(-40)).to eq("deep")
    end
  end
end
