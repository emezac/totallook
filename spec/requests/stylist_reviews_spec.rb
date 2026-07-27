# frozen_string_literal: true

require "rails_helper"

RSpec.describe "StylistReviews", type: :request do
  let(:account) { Account.create!(name: "Test Atelier", slug: "test-atelier-#{SecureRandom.hex(4)}", plan: "enterprise", a2a_key: "key_spec_#{SecureRandom.hex(4)}") }
  let(:consumer) { Consumer.create!(account: account, external_ref: "spec_shopper") }
  let(:garment) { Garment.create!(account: account, sku: "SPEC-GARMENT-01", name: "Spec Garment", category: "dress", primary_color_hex: "#123456") }
  let(:recommendation) do
    TotalLookRecommendation.create!(
      account: account,
      consumer: consumer,
      garment: garment,
      status: "pending_hitl",
      rationale: "Needs review"
    )
  end

  let!(:suggestion) do
    Agentkit::SuggestionRecord.create!(
      source_agent: "TotalLookFlow",
      suggestion_type: "stylist_review",
      title: "Stylist review needed",
      description: "Low fit confidence",
      tenant_key: "account:#{account.id}",
      status: "pending",
      payload: { "recommendation_id" => recommendation.id, "sku" => garment.sku }
    )
  end

  describe "POST /stylist_reviews/:id/approve" do
    it "approves the pending HITL suggestion and updates recommendation status" do
      post approve_stylist_review_path(suggestion.id)

      expect(response).to redirect_to(root_path)
      expect(suggestion.reload.status).to eq("accepted")
      expect(recommendation.reload.status).to eq("delivered")
    end
  end

  describe "POST /stylist_reviews/:id/reject" do
    it "rejects the pending HITL suggestion and marks recommendation as rejected" do
      post reject_stylist_review_path(suggestion.id), params: { code: "not_valuable", reason: "Fit issue" }

      expect(response).to redirect_to(root_path)
      expect(suggestion.reload.status).to eq("rejected")
      expect(recommendation.reload.status).to eq("rejected")
    end
  end
end
