# frozen_string_literal: true

require "rails_helper"

RSpec.describe TotalLookCoordinatorAgent do
  let(:account)  { Account.create!(name: "Aurora Atelier", slug: "aurora-atelier", a2a_key: "key_aurora") }
  let(:user)     { User.create!(email: "stylist@aurora.example", password: "pass!", account: account) }
  let(:consumer) { Consumer.create!(account: account, external_ref: "client_101", fit_preference: "slim") }
  let!(:garment) { Garment.create!(account: account, sku: "SKU-DRESS-01", name: "Summer Dress", category: "dress", primary_color_hex: "#FF7F50", image_url: "https://example.com/dress.jpg") }

  before do
    # Selection and copywriting moved out of the coordinator into their own
    # agents when the pipeline became TotalLookFlow, so the stubs follow them.
    allow_any_instance_of(GarmentSelectionAgent).to receive(:chat)
      .and_return({ sku: "SKU-DRESS-01", reason: "matches the palette", confidence: 0.9 })
    allow_any_instance_of(RationaleAgent).to receive(:chat)
      .and_return("Flatters the warm undertone.")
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

  it "filters a materialized garment pool for an adaptive-needs consumer" do
    consumer.update!(adaptive_needs: true)
    garment.update!(adaptive_friendly: true)

    rec = described_class.new(user: user, account: account).call(
      consumer: consumer,
      selfie_url: nil,
      body_photo_url: "https://example.com/body.jpg",
      garment_pool: [garment]
    )

    expect(rec).to be_persisted
    expect(rec.garment).to eq(garment)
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
    # Stub `try_on`, not `apparel_vto`: the agent calls the former, and
    # `apparel_vto` merely delegates to it. Stubbing the delegator left
    # FakeClient#try_on returning `rand(0.55..0.98)`, so this example only
    # passed on the ~58% of seeds where the roll landed under 0.8.
    allow_any_instance_of(YouCam::FakeClient).to receive(:try_on).and_return(
      { "try_on_image_url" => "https://fake.youcam.local/vto/low.jpg",
        "fit_confidence" => 0.65, "category" => "cloth" }
    )

    agent = described_class.new(user: user, account: account)
    rec = agent.call(
      consumer: consumer,
      selfie_url: "https://example.com/selfie.jpg",
      body_photo_url: "https://example.com/body.jpg"
    )

    expect(rec.status).to eq("pending_hitl")
    expect(Agentkit::HITL.pending.size).to eq(1)
    expect(Agentkit::HITL.pending.first.suggestion_type).to eq("stylist_review")
  end

  it "degrades to fashion-only when the selfie fails, instead of aborting" do
    allow_any_instance_of(SkinDiagnosticAgent).to receive(:call).and_raise(YouCam::ApiError, "face too small")

    rec = described_class.new(user: user, account: account).call(
      consumer: consumer,
      selfie_url: "https://example.com/bad-selfie.jpg",
      body_photo_url: "https://example.com/body.jpg"
    )

    expect(rec).to be_persisted
    expect(rec.skin_profile).to be_nil
    expect(rec.rationale).to be_present
  end

  it "records the pipeline as a run with a step per stage" do
    described_class.new(user: user, account: account).call(
      consumer: consumer, selfie_url: nil, body_photo_url: "https://example.com/body.jpg"
    )

    run = Agentkit::RunRecord.order(:id).last
    expect(run.flow_name).to eq("TotalLookFlow")
    expect(run.status).to eq("completed")
    expect(run.steps.pluck(:step_name))
      .to include("diagnose_skin", "filter_candidates", "select_garment", "try_on", "persist")
  end
end
