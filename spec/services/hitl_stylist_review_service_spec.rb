# frozen_string_literal: true

require "rails_helper"

RSpec.describe HITLStylistReviewService do
  let(:account)       { Account.create!(name: "Aurora Atelier", slug: "aurora-atelier", a2a_key: "key_aurora") }
  let(:user)          { User.create!(email: "stylist@aurora.example", password: "pass!", account: account) }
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
    Agentkit::HITL.suggest!(
      type: "stylist_review",
      title: "Recommendation review",
      description: "Confianza baja",
      source_agent: "TotalLookFlow",
      suggestable: recommendation,
      # The handler registered in config/initializers/agentkit.rb applies the
      # decision to this recommendation.
      payload: { "recommendation_id" => recommendation.id }
    )
  end

  it "approves the suggestion and marks the recommendation as delivered" do
    described_class.approve(suggestion.id, user: user)

    recommendation.reload

    # A Suggestion is a value object read from the store, not a live AR record:
    # re-read it instead of reloading in place.
    expect(Agentkit::HITL.find(suggestion.id).status).to eq("accepted")
    expect(recommendation.status).to eq("delivered")
  end

  it "permite al estilista reemplazar la prenda (override)" do
    described_class.override(suggestion.id, new_garment: alt_garment, user: user, rationale: "Mejor ajuste")

    recommendation.reload

    expect(Agentkit::HITL.find(suggestion.id).status).to eq("accepted")
    expect(recommendation.garment).to eq(alt_garment)
    expect(recommendation.rationale).to eq("Mejor ajuste")
    expect(recommendation.status).to eq("delivered_overridden")
  end

  it "rejects the suggestion and marks the recommendation as rejected" do
    # v2 requires a code from the closed taxonomy; free text goes in `reason`.
    described_class.reject(suggestion.id, user: user, code: :already_done, reason: "Sin stock")

    recommendation.reload

    expect(Agentkit::HITL.find(suggestion.id).status).to eq("rejected")
    expect(recommendation.status).to eq("rejected")
  end

  it "records the stylist's override as an edit in the decision ledger" do
    described_class.override(suggestion.id, new_garment: alt_garment, user: user, rationale: "Mejor ajuste")

    entry = Agentkit::HITL.ledger.entries.last
    expect(entry.decision).to eq("edited")
    expect(entry.mode).to eq("human")
    expect(entry.edit_distance).to be > 0
  end

  it "rejects free-text reason codes" do
    expect { described_class.reject(suggestion.id, user: user, code: "porque si") }
      .to raise_error(Agentkit::UnknownRejectionCode)
  end
end
