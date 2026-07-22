# frozen_string_literal: true

require "rails_helper"

RSpec.describe HITLStylistReviewService do
  let(:account)       { Account.create!(name: "Zara Chic", slug: "zara-chic", a2a_key: "key_zara") }
  let(:user)          { User.create!(email: "stylist@zara.com", password: "pass!", account: account) }
  let(:consumer)      { Consumer.create!(account: account, external_ref: "client_101") }
  let(:garment)       { Garment.create!(account: account, sku: "SKU-ORIGINAL", name: "Original Dress", category: "dress", image_url: "https://example.com/orig.jpg") }
  let(:alt_garment)   { Garment.create!(account: account, sku: "SKU-ALT", name: "Alternative Dress", category: "dress", image_url: "https://example.com/alt.jpg") }

  let(:recommendation) do
    TotalLookRecommendation.create!(
      account: account,
      consumer: consumer,
      garment: garment,
      rationale: "AI suggested",
      status: "pending_hitl"
    )
  end

  let!(:suggestion) do
    Agentkit::HITLEngine.suggest!(
      type: "stylist_review",
      title: "Recommendation review",
      description: "Confianza baja",
      source_agent: "TotalLookCoordinatorAgent",
      user: user,
      suggestable: recommendation
    )
  end

  it "approves the suggestion and marks the recommendation as delivered" do
    described_class.approve(suggestion.id, user: user)

    suggestion.reload
    recommendation.reload

    expect(suggestion.status).to eq("accepted")
    expect(recommendation.status).to eq("delivered")
  end

  it "permite al estilista reemplazar la prenda (override)" do
    described_class.override(suggestion.id, new_garment: alt_garment, user: user, rationale: "Mejor ajuste")

    suggestion.reload
    recommendation.reload

    expect(suggestion.status).to eq("accepted")
    expect(recommendation.garment).to eq(alt_garment)
    expect(recommendation.rationale).to eq("Mejor ajuste")
    expect(recommendation.status).to eq("delivered_overridden")
  end

  it "rejects the suggestion and marks the recommendation as rejected" do
    described_class.reject(suggestion.id, user: user, reason: "Sin stock")

    suggestion.reload
    recommendation.reload

    expect(suggestion.status).to eq("rejected")
    expect(recommendation.status).to eq("rejected")
  end
end
