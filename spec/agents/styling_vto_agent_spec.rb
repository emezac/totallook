# frozen_string_literal: true

require "rails_helper"

RSpec.describe StylingVTOAgent do
  let(:account)  { Account.create!(name: "Aurora Atelier", slug: "aurora-atelier", a2a_key: "key_aurora") }
  let(:user)     { User.create!(email: "stylist@aurora.example", password: "pass!", account: account) }
  let(:consumer) { Consumer.create!(account: account, external_ref: "client_101") }
  let(:garment)  { Garment.create!(account: account, sku: "SKU-DRESS-01", name: "Summer Dress", category: "dress", image_url: "https://example.com/dress.jpg") }

  it "creates a VtoResult and memorises the observation" do
    agent = described_class.new(user: user, account: account)
    vto = agent.call(consumer, garment, body_photo_url: "https://example.com/body.jpg")

    expect(vto).to be_persisted
    expect(vto.try_on_image_url).to be_present
    expect(vto.fit_confidence).to be > 0.0

    memories = Agentkit::Memory.all(source_agent: "StylingVTOAgent")
    expect(memories.count).to eq(1)
    expect(memories.first.content).to include(garment.sku)
  end
end
