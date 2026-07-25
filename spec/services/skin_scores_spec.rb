# frozen_string_literal: true

require "rails_helper"

# The engine returns two numbers per concern and the vendor is unusually frank
# about why:
#
#   "ui_score … We adjust the raw scores to produce more favorable results,
#    acknowledging that consumers generally prefer positive evaluations."
#
# Deciding on the number that was calibrated to look good under-reports. This
# changes what the system recommends, so it is pinned.
RSpec.describe "Skin concern scoring" do
  let(:client) { YouCam::RealClient.allocate }

  # The vendor's own documented example: genuinely low hydration that reads as
  # comfortable on the friendly scale.
  DOC_EXAMPLE = { raw: 48.69, ui: 70 }.freeze

  def concerns_for(raw:, ui:)
    client.send(:concerns_from, { "moisture" => raw }, { "moisture" => ui })
  end

  it "catches the case the friendly scale hides" do
    expect(concerns_for(**DOC_EXAMPLE)).to eq(["moisture"])
  end

  it "would have missed it deciding on ui_score" do
    expect(DOC_EXAMPLE[:ui]).to be >= YouCam::RealClient::SKIN_CONCERN_THRESHOLD
    expect(DOC_EXAMPLE[:raw]).to be < YouCam::RealClient::SKIN_CONCERN_THRESHOLD
  end

  it "leaves healthy skin alone" do
    expect(concerns_for(raw: 89.7, ui: 85)).to be_empty
  end

  # Not every concern comes back with both numbers.
  it "falls back to ui_score when raw is absent" do
    expect(client.send(:concerns_from, { "pore" => nil }, { "pore" => 40 })).to eq(["pore"])
    expect(client.send(:concerns_from, { "pore" => nil }, { "pore" => 90 })).to be_empty
  end

  it "is tunable without a deploy" do
    expect(YouCam::RealClient::SKIN_CONCERN_THRESHOLD).to eq(60)
  end

  # A fake that returned one scale would let specs pass while the real client
  # decided on a different one.
  describe "the fake client" do
    subject(:result) { YouCam::FakeClient.new.skin_analysis(image_url: "https://e.com/s.jpg") }

    it "returns both scales, shaped like the engine's" do
      expect(result["scores"].keys).to match_array(result["raw_scores"].keys)
      result["raw_scores"].each do |action, raw|
        expect(result["scores"][action]).to be >= raw,
          "ui_score is calibrated upward, so it should not sit below raw for #{action}"
      end
    end

    it "decides its concerns on raw, like the real one" do
      expected = result["raw_scores"]
                 .select { |_a, raw| raw < YouCam::RealClient::SKIN_CONCERN_THRESHOLD }.keys
      expect(result["concerns"]).to match_array(expected)
    end
  end
end
