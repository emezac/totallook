# frozen_string_literal: true

require "rails_helper"

RSpec.describe "A2A API Protocol", type: :request do
  let(:account)  { Account.create!(name: "Zara Chic", slug: "zara-chic", a2a_key: "key_zara_secret_123") }
  let!(:garment) { Garment.create!(account: account, sku: "SKU-ZARA-01", name: "Floral Dress", category: "dress", primary_color_hex: "#FF5733", image_url: "https://example.com/floral.jpg") }

  before do
    allow_any_instance_of(TotalLookCoordinatorAgent).to receive(:chat).and_return("SKU-ZARA-01")
  end

  describe "POST /api/v1/a2a/agent_cards" do
    it "devuelve 401 sin la llave X-A2A-Key" do
      post "/api/v1/a2a/agent_cards"
      expect(response).to have_http_status(:unauthorized)
      expect(JSON.parse(response.body)).to include("error")
    end

    it "returns the agent cards for a valid key" do
      post "/api/v1/a2a/agent_cards", headers: { "X-A2A-Key" => "key_zara_secret_123" }

      expect(response).to have_http_status(:ok)
      json = JSON.parse(response.body)
      expect(json["protocol"]).to eq("A2A")
      expect(json["account"]["name"]).to eq("Zara Chic")
      expect(json["agents"].size).to eq(3)
    end
  end

  describe "POST /api/v1/a2a/invoke" do
    it "runs the multi-tenant agentic recommendation and returns JSON" do
      post "/api/v1/a2a/invoke",
           headers: { "X-A2A-Key" => "key_zara_secret_123" },
           params: {
             consumer_ref: "ext_user_999",
             selfie_url: "https://example.com/face.jpg",
             body_photo_url: "https://example.com/body.jpg"
           }

      expect(response).to have_http_status(:ok)
      json = JSON.parse(response.body)
      expect(json["status"]).to be_present
      expect(json["garment"]["sku"]).to eq("SKU-ZARA-01")
      expect(json["vto_image_url"]).to be_present
      expect(json["rationale"]).to be_present
    end
  end
end
