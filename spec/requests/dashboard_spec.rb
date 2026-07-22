# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Mission Control Dashboard", type: :request do
  let!(:account) { Account.create!(name: "Zara Chic", slug: "zara-chic", a2a_key: "key_zara_demo") }

  it "renders dashboard successfully on GET /" do
    get "/"
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("TotalLook Engine")
    expect(response.body).to include("Zara Chic")
  end

  it "filters dashboard metrics when passing account_id parameter" do
    get "/?account_id=#{account.id}"
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("key_zara_demo")
  end
end
