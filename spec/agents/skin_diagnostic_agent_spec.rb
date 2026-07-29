# frozen_string_literal: true

require "rails_helper"

RSpec.describe SkinDiagnosticAgent do
  let(:account)  { Account.create!(name: "Aurora Atelier", slug: "aurora-atelier", a2a_key: "key_aurora") }
  let(:user)     { User.create!(email: "stylist@aurora.example", password: "pass!", account: account) }
  let(:consumer) { Consumer.create!(account: account, external_ref: "client_101") }

  it "creates a SkinProfile and memorises the observation" do
    agent = described_class.new(user: user, account: account)
    profile = agent.call(consumer, selfie_url: "https://example.com/selfie.jpg")

    expect(profile).to be_persisted
    expect(profile.undertone).to be_present
    expect(profile.seasonal_palette).to be_present

    memories = Agentkit::Memory.all(source_agent: "SkinDiagnosticAgent")
    expect(memories.count).to eq(1)
    expect(memories.first.content).to include(profile.undertone)
  end
end
