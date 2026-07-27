# frozen_string_literal: true

require "rails_helper"

RSpec.describe GarmentColorMatcher do
  let(:profile_class) { Struct.new(:seasonal_palette, :undertone) }

  let(:garments) do
    [
      Garment.new(sku: "TUX-WINTER-01", primary_color_hex: "#111214"),
      Garment.new(sku: "TUX-SPRING-02", primary_color_hex: "#E8DDC7"),
      Garment.new(sku: "TUX-AUTUMN-03", primary_color_hex: "#3A261F"),
      Garment.new(sku: "TUX-SUMMER-04", primary_color_hex: "#596675")
    ]
  end

  {
    "Light Spring" => "TUX-SPRING-02",
    "Warm Autumn" => "TUX-AUTUMN-03",
    "Soft Summer" => "TUX-SUMMER-04",
    "Cool Winter" => "TUX-WINTER-01"
  }.each do |palette, expected_sku|
    it "ranks the controlled #{palette} tuxedo first" do
      result = described_class.rank(garments, profile_class.new(palette, "test"))

      expect(result.first[:garment].sku).to eq(expected_sku)
      expect(result.first[:score]).to eq(100.0)
      expect(result.first[:delta_e]).to eq(0.0)
      expect(result.first[:method]).to eq("cie76-seasonal-v1")
    end
  end

  it "returns no evidence when no facial colour profile is available" do
    expect(described_class.rank(garments, nil)).to eq([])
  end
end
