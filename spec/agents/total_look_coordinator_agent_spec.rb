# frozen_string_literal: true

require "rails_helper"

RSpec.describe TotalLookCoordinatorAgent do
  let(:account)  { Account.create!(name: "Zara Chic", slug: "zara-chic", a2a_key: "key_zara") }
  let(:user)     { User.create!(email: "stylist@zara.com", password: "pass!", account: account) }
  let(:consumer) { Consumer.create!(account: account, external_ref: "client_101", fit_preference: "slim") }
  let!(:garment) { Garment.create!(account: account, sku: "SKU-DRESS-01", name: "Summer Dress", category: "dress", primary_color_hex: "#FF7F50", image_url: "https://example.com/dress.jpg") }

  before do
    allow_any_instance_of(described_class).to receive(:chat).and_return("SKU-DRESS-01")
  end

  it "coordinates skin diagnosis, filtering, VTO and rationale" do
    agent = described_class.new(user: user, account: account)
    rec = agent.call(
      consumer: consumer,
      selfie_url: "https://example.com/selfie.jpg",
      body_photo_url: "https://example.com/body.jpg"
    )

    expect(rec).to be_persisted
    expect(rec.garment).to eq(garment)
    expect(rec.skin_profile).to be_present
    expect(rec.vto_result).to be_present
    expect(rec.rationale).to be_present
  end

  it "raises NoEligibleGarmentsError when the catalog has no eligible garments" do
    garment.destroy!
    agent = described_class.new(user: user, account: account)

    expect {
      agent.call(
        consumer: consumer,
        selfie_url: "https://example.com/selfie.jpg",
        body_photo_url: "https://example.com/body.jpg"
      )
    }.to raise_error(TotalLookCoordinatorAgent::NoEligibleGarmentsError)
  end

  it "escalates to HITL when fit_confidence is below 0.8" do
    allow_any_instance_of(YouCam::FakeClient).to receive(:apparel_vto).and_return(
      { "try_on_image_url" => "https://fake.youcam.local/vto/low.jpg", "fit_confidence" => 0.65 }
    )

    agent = described_class.new(user: user, account: account)
    rec = agent.call(
      consumer: consumer,
      selfie_url: "https://example.com/selfie.jpg",
      body_photo_url: "https://example.com/body.jpg"
    )

    expect(rec.status).to eq("pending_hitl")
    expect(Agentkit::AgentSuggestion.where(user: user).count).to eq(1)
  end
end
