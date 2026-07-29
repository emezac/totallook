# frozen_string_literal: true

require "rails_helper"

RSpec.describe "A2A API Protocol", type: :request do
  let(:account)  { Account.create!(name: "Aurora Atelier", slug: "aurora-atelier", a2a_key: "key_aurora_secret_123") }
  let!(:garment) { Garment.create!(account: account, sku: "SKU-AURORA-01", name: "Floral Dress", category: "dress", primary_color_hex: "#FF5733", image_url: "https://example.com/floral.jpg") }

  before do
    allow_any_instance_of(GarmentSelectionAgent).to receive(:chat).and_return(
      { sku: "SKU-AURORA-01", reason: "Strongest eligible colour and fit match.", confidence: 0.9 }
    )
    allow_any_instance_of(RationaleAgent).to receive(:chat)
      .and_return("A retailer-curated match supported by measured colour evidence.")
  end

  describe "POST /api/v1/a2a/agent_cards" do
    it "devuelve 401 sin la llave X-A2A-Key" do
      post "/api/v1/a2a/agent_cards"
      expect(response).to have_http_status(:unauthorized)
      expect(JSON.parse(response.body)).to include("error")
    end

    it "returns the agent cards for a valid key" do
      post "/api/v1/a2a/agent_cards", headers: { "X-A2A-Key" => "key_aurora_secret_123" }

      expect(response).to have_http_status(:ok)
      json = JSON.parse(response.body)
      expect(json["protocol"]).to eq("A2A")
      expect(json["account"]["name"]).to eq("Aurora Atelier")
      expect(json["agents"].size).to eq(3)
      expect(json["collections"]).to include(
        hash_including("id" => "dress", "category" => "dress", "garments" => 1)
      )
      expect(json["integration"]).to include(
        "mode" => "simulated",
        "simulated" => true,
        "provider" => "TotalLook deterministic simulator"
      )
    end

    it "discloses live mode without making a provider call" do
      ClimateControl.modify YOUCAM_MODE: "real", YOUCAM_API: "test-server-key" do
        post "/api/v1/a2a/agent_cards", headers: { "X-A2A-Key" => account.a2a_key }
      end

      expect(response).to have_http_status(:ok)
      expect(JSON.parse(response.body)["integration"]).to include(
        "mode" => "live",
        "configured" => true,
        "simulated" => false,
        "provider" => "Perfect Corp YouCam API"
      )
    end
  end

  describe "POST /api/v1/a2a/invoke" do
    it "runs the multi-tenant agentic recommendation and returns JSON" do
      post "/api/v1/a2a/invoke",
           headers: { "X-A2A-Key" => "key_aurora_secret_123" },
           params: {
             consumer_ref: "ext_user_999",
             selfie_url: "https://example.com/face.jpg",
             body_photo_url: "https://example.com/body.jpg"
           }

      expect(response).to have_http_status(:ok)
      json = JSON.parse(response.body)
      expect(json["status"]).to be_present
      expect(json["garment"]["sku"]).to eq("SKU-AURORA-01")
      expect(json["vto_image_url"]).to be_present
      expect(json["rationale"]).to be_present
    end

    it "runs the pipeline from a tenant-scoped guided camera capture" do
      consumer = account.consumers.create!(external_ref: "camera_session")
      capture = account.skin_captures.create!(
        consumer: consumer,
        source: "url",
        status: "unverified",
        image_url: "https://example.com/camera-selfie.jpg"
      )

      expect_any_instance_of(TotalLookCoordinatorAgent).to receive(:call)
        .with(hash_including(skin_capture: capture))
        .and_call_original

      post "/api/v1/a2a/invoke",
           headers: { "X-A2A-Key" => account.a2a_key },
           params: {
             consumer_ref: consumer.external_ref,
             skin_capture_id: capture.id,
             body_photo_url: "https://example.com/body.jpg"
           }

      expect(response).to have_http_status(:ok)
      expect(JSON.parse(response.body)).to include("skin_analyzed" => true)
    end

    it "scopes the formalwear experiment and returns auditable colour evidence" do
      consumer = account.consumers.create!(
        external_ref: "tuxedo_test",
        adaptive_needs: true
      )
      tuxedo = account.garments.create!(
        sku: "TUX-WINTER-01", name: "Obsidian Peak-Lapel Tuxedo",
        category: "mens_tuxedo", primary_color_hex: "#111214",
        image_url: "https://example.com/tuxedo.jpg",
        adaptive_friendly: true
      )

      post "/api/v1/a2a/invoke",
           headers: { "X-A2A-Key" => account.a2a_key },
           params: {
             consumer_ref: consumer.external_ref,
             selfie_url: "https://example.com/male-face.jpg",
             body_photo_url: "https://example.com/male-body.jpg",
             collection: "mens_tuxedos"
           }

      expect(response).to have_http_status(:ok)
      json = JSON.parse(response.body)
      expect(json.dig("garment", "sku")).to eq(tuxedo.sku)
      expect(json["color_match"]).to include(
        "method" => "cie76-seasonal-v1",
        "garment_hex" => "#111214"
      )
      expect(json.dig("color_match", "score")).to be_between(0.0, 100.0)
    end

    it "cannot use a camera capture owned by another tenant" do
      other = Account.create!(name: "Other", slug: "other", a2a_key: "key_other")
      capture = other.skin_captures.create!(
        source: "url", status: "unverified",
        image_url: "https://example.com/private-selfie.jpg"
      )

      post "/api/v1/a2a/invoke",
           headers: { "X-A2A-Key" => account.a2a_key },
           params: {
             consumer_ref: "camera_session",
             skin_capture_id: capture.id,
             body_photo_url: "https://example.com/body.jpg"
           }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(JSON.parse(response.body)["error"]).to include("does not belong to this tenant")
    end

    it "cannot attach another shopper's capture inside the same tenant" do
      owner = account.consumers.create!(external_ref: "camera_owner")
      capture = account.skin_captures.create!(
        consumer: owner, source: "url", status: "unverified",
        image_url: "https://example.com/session-private.jpg"
      )

      post "/api/v1/a2a/invoke",
           headers: { "X-A2A-Key" => account.a2a_key },
           params: {
             consumer_ref: "different_session",
             skin_capture_id: capture.id,
             body_photo_url: "https://example.com/body.jpg"
           }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(JSON.parse(response.body)["error"]).to include("shopper session")
    end
  end

  describe "POST /api/v1/a2a/tryon" do
    it "accepts a browser-uploaded body photo for the dedicated AI Clothes demo" do
      upload = Rack::Test::UploadedFile.new(
        Rails.root.join("public/tuxedos/obsidian-black.png"),
        "image/png"
      )

      post "/api/v1/a2a/tryon",
           headers: { "X-A2A-Key" => account.a2a_key },
           params: {
             consumer_ref: "uploaded_vto_demo",
             garment_sku: garment.sku,
             body_photo: upload
           }

      expect(response).to have_http_status(:ok)
      json = JSON.parse(response.body)
      expect(json).to include(
        "status" => "delivered",
        "feature" => "cloth-v3",
        "provider" => "TotalLook deterministic simulator"
      )
      expect(json.dig("integration", "mode")).to eq("simulated")
      expect(json.dig("integration", "simulated")).to be(true)
      expect(json.dig("garment", "sku")).to eq(garment.sku)
    end

    it "routes the men's footwear demo to Shoes VTO with explicit male gender" do
      shoes = account.garments.create!(
        sku: "SHOE-MENS-01",
        name: "Black Cap-Toe Oxford Shoes",
        category: "shoes",
        image_url: "https://example.com/oxford-shoes.png"
      )

      expect_any_instance_of(StylingVTOAgent).to receive(:call)
        .with(
          an_instance_of(Consumer),
          shoes,
          body_photo_url: "https://example.com/male-body.png",
          category: nil,
          gender: "male"
        )
        .and_call_original

      post "/api/v1/a2a/tryon",
           headers: { "X-A2A-Key" => account.a2a_key },
           params: {
             consumer_ref: "mens_footwear_demo",
             garment_sku: shoes.sku,
             body_photo_url: "https://example.com/male-body.png",
             gender: "male"
           }

      expect(response).to have_http_status(:ok)
      expect(JSON.parse(response.body)).to include(
        "status" => "delivered",
        "feature" => "shoes",
        "vto_category" => "shoes"
      )
    end
  end
end
