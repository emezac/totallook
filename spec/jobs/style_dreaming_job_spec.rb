# frozen_string_literal: true

require "rails_helper"

RSpec.describe StyleDreamingJob do
  let(:account) { Account.create!(name: "Aurora Atelier", slug: "aurora-atelier", a2a_key: "key_aurora") }
  let(:user)    { User.create!(email: "stylist@aurora.example", password: "pass!", account: account) }

  before do
    Agentkit.config.memory.dreaming.min_recalls = 0
    # The fake adapter derives embeddings from a content hash, so "semantic"
    # distance between two different strings is meaningless — cluster on a
    # permissive threshold instead of pretending the vectors mean something.
    Agentkit.config.memory.dreaming.threshold = 0.95
    Agentkit::LLM.adapter = Agentkit::LLM::Adapters::Fake.new
    Agentkit::LLM::Adapters::Fake.respond_with(
      "Tendencia detectada: Preferencia por prendas coral en paletas Primavera Clara."
    )
  end

  it "synthesises recent memories into a brand-level style pattern" do
    context = Agentkit::Context.new(account: account)
    2.times do |i|
      Agentkit::Memory.store(
        "Consumer #{i} tried on Summer Dress with a warm undertone.",
        source_agent: "StylingVTOAgent", tags: ["vto"], type: "observation",
        confidence: 0.85, context: context
      )
    end

    described_class.new.perform

    insights = Agentkit::Memory.all(account_id: account.id, types: ["insight"])
    expect(insights.size).to be >= 1
    expect(insights.first.content).to include("Tendencia detectada")
  end

  it "can preview the consolidation without writing anything" do
    context = Agentkit::Context.new(account: account)
    2.times { |i| Agentkit::Memory.store("obs #{i} coral dress warm", context: context) }

    trace = described_class.new.consolidate_for(account, dry_run: true)

    expect(trace.status).to eq("dry_run")
    expect(Agentkit::Memory.all(account_id: account.id, types: ["insight"])).to be_empty
  end

  it "finaliza limpiamente si no existen memorias recientes" do
    expect { described_class.new.perform }.not_to raise_error
  end
end
