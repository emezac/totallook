# frozen_string_literal: true

require "rails_helper"

RSpec.describe GarmentSelectionAgent do
  let(:profile_class) { Struct.new(:seasonal_palette, :undertone) }
  let(:consumer_input_class) { Struct.new(:fit_preference) }

  let(:account) { Account.create!(name: "Aurora", slug: "aurora-selection", a2a_key: "key_aurora_selection") }
  let(:user) { User.create!(email: "selection@aurora.local", password: "pass!", account: account) }
  let(:winter) do
    Garment.new(account: account, sku: "TUX-WINTER-01", name: "Obsidian",
                category: "mens_tuxedo", primary_color_hex: "#111214")
  end
  let(:spring) do
    Garment.new(account: account, sku: "TUX-SPRING-02", name: "Warm Ivory",
                category: "mens_tuxedo", primary_color_hex: "#E8DDC7")
  end

  it "overrides an LLM choice that is materially weaker than the measured colour match" do
    agent = described_class.new(user: user, account: account)
    allow(agent).to receive(:chat).and_return(
      { sku: spring.sku, reason: "A stylist preference outside the measured palette.", confidence: 0.9 }
    )

    selected = agent.call(
      skin_profile: profile_class.new("Cool Winter", "cool"),
      candidates: [spring, winter],
      consumer: consumer_input_class.new("regular"),
      precedents: []
    )

    expect(selected).to eq(winter)
  end

  it "uses the deterministic ranking when the model response is invalid" do
    agent = described_class.new(user: user, account: account)
    allow(agent).to receive(:chat).and_raise(Agentkit::LLMError, "offline")

    selected = agent.call(
      skin_profile: profile_class.new("Light Spring", "warm"),
      candidates: [winter, spring],
      consumer: consumer_input_class.new("regular"),
      precedents: []
    )

    expect(selected).to eq(spring)
  end
end
