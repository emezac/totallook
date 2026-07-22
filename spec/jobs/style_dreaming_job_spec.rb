# frozen_string_literal: true

require "rails_helper"

RSpec.describe StyleDreamingJob do
  let(:account) { Account.create!(name: "Zara Chic", slug: "zara-chic", a2a_key: "key_zara") }
  let(:user)    { User.create!(email: "stylist@zara.com", password: "pass!", account: account) }

  before do
    allow_any_instance_of(ApplicationAgent).to receive(:chat).and_return(
      "Tendencia detectada: Preferencia por prendas coral en paletas Primavera Clara."
    )
  end

  it "synthesises recent memories into a brand-level style pattern" do
    Agentkit::Memory.create!(
      user: user,
      account: account,
      content: "Consumer 1 tried on Summer Dress with a warm undertone.",
      tags: ["skin_profile"],
      memory_type: "observation",
      confidence: 0.85
    )

    described_class.new.perform

    brand_memories = Agentkit::Memory.where(account_id: account.id, memory_type: "pattern")
    expect(brand_memories.count).to eq(1)
    expect(brand_memories.first.content).to include("Tendencia detectada")
  end

  it "finaliza limpiamente si no existen memorias recientes" do
    expect { described_class.new.perform }.not_to raise_error
  end
end
