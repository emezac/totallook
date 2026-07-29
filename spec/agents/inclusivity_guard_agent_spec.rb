# frozen_string_literal: true

require "rails_helper"

RSpec.describe InclusivityGuardAgent do
  let(:account) { Account.create!(name: "Invasive Fashion", slug: "invasive", a2a_key: "key_inv") }

  let!(:adaptive_dress) do
    Garment.create!(
      account: account,
      sku: "SKU-ADAPTIVE-01",
      name: "Easy Open Dress",
      category: "dress",
      adaptive_friendly: true,
      size_chart: { "M" => { "bust_min" => 80, "bust_max" => 100 } }
    )
  end

  let!(:standard_dress) do
    Garment.create!(
      account: account,
      sku: "SKU-STD-01",
      name: "Standard Zip Dress",
      category: "dress",
      adaptive_friendly: false,
      size_chart: { "M" => { "bust_min" => 80, "bust_max" => 100 } }
    )
  end

  it "filtra prendas no adaptativas si el consumidor requiere ropa adaptativa" do
    consumer = Consumer.create!(
      account: account,
      external_ref: "client_adaptive",
      adaptive_needs: true,
      body_measurements: { "bust" => 90 }
    )

    result = described_class.filter(account.garments, consumer)
    expect(result).to include(adaptive_dress)
    expect(result).not_to include(standard_dress)
  end

  it "aplica la misma política cuando Agentkit materializa el catálogo como Array" do
    consumer = Consumer.create!(
      account: account,
      external_ref: "client_materialized",
      adaptive_needs: true,
      body_measurements: { "bust" => 90 }
    )

    result = described_class.filter(account.garments.to_a, consumer)

    expect(result).to eq([adaptive_dress])
  end

  it "filtra prendas fuera del rango de medidas corporales" do
    consumer = Consumer.create!(
      account: account,
      external_ref: "client_out_of_range",
      adaptive_needs: false,
      body_measurements: { "bust" => 150 }
    )

    result = described_class.filter(account.garments, consumer)
    expect(result).to be_empty
  end
end
