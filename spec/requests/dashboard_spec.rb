# frozen_string_literal: true

require "rails_helper"

# This spec asked for "/" and had been reading the public landing page ever
# since the routes changed — root is landing#index and the dashboard moved to
# /hub. It failed on the account name, and its second example passed only by
# coincidence: the landing page publishes a demo tenant's a2a_key, so the
# string it looked for happened to be on the page it was not meant to be on.
RSpec.describe "Mission Control Dashboard", type: :request do
  let!(:account) { Account.create!(name: "Aurora Atelier", slug: "aurora-atelier", a2a_key: "key_aurora_demo") }

  it "renders" do
    get hub_path
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("TotalLook Engine")
  end

  it "shows the tenant it is scoped to" do
    get hub_path
    expect(response.body).to include("Aurora Atelier")
  end

  it "filters to the account passed in" do
    other = Account.create!(name: "Aurora Atelier", slug: "aurora-#{SecureRandom.hex(3)}",
                            a2a_key: "key_aurora_#{SecureRandom.hex(3)}")
    Garment.create!(account: other, sku: "AUR-1", name: "Silk Slip", category: "dress",
                    image_url: "https://example.com/a.jpg")
    Garment.create!(account: account, sku: "ZAR-1", name: "Wool Coat", category: "top",
                    image_url: "https://example.com/z.jpg")

    get hub_path(account_id: other.id)

    expect(response.body).to include("AUR-1")
    expect(response.body).not_to include("ZAR-1")
  end

  # An operator mistyping an id should get a page, not an error.
  it "falls back to a real account when given an id that does not exist" do
    get hub_path(account_id: 0)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Aurora Atelier")
  end
end

RSpec.describe "B2B2C product surfaces", type: :request do
  it "positions TotalLook as retailer infrastructure, not a consumer destination" do
    get root_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Your customer stays in your store")
    expect(response.body).to include("TotalLook is not another")
    expect(response.body).to include("Enter a client storefront")
  end

  it "publishes the designated demo tenant's key" do
    demo = Account.create!(name: "Demo", slug: StorefrontController::DEMO_SLUG,
                           a2a_key: "key_demo_public")

    get storefront_demo_path
    expect(response.body).to include(demo.a2a_key)
    expect(response.body).to include("Aurora Atelier")
    expect(response.body).to include("demo_session_")
  end

  it "renders the controlled menswear colour lab inside the retailer storefront" do
    demo = Account.create!(name: "Demo", slug: StorefrontController::DEMO_SLUG,
                           a2a_key: "key_demo_tuxedos")
    %w[TUX-WINTER-01 TUX-SPRING-02 TUX-AUTUMN-03 TUX-SUMMER-04].each do |sku|
      demo.garments.create!(
        sku: sku, name: sku, category: "mens_tuxedo",
        primary_color_hex: "#111214", image_url: "/tuxedos/#{sku.downcase}.png"
      )
    end

    get storefront_demo_path

    expect(response.body).to include("The Tuxedo Colour Lab")
    expect(response.body).to include("Four palettes")
    expect(response.body).to include("cie76-seasonal-v1")
    expect(response.body).to include("mens_tuxedos")
    expect(response.body).to include("AI Clothes Virtual Try-On")
    expect(response.body).to include("Generate real AI Clothes try-on")
  end

  it "publishes nothing when the demo tenant is not seeded" do
    real = Account.create!(name: "Real Store", slug: "real-store", a2a_key: "key_real_secret")

    get storefront_demo_path

    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include(real.a2a_key)
  end

  it "never renders an A2A credential on the platform landing page" do
    demo = Account.create!(name: "Demo", slug: StorefrontController::DEMO_SLUG,
                           a2a_key: "key_demo_public")

    get root_path

    expect(response.body).not_to include(demo.a2a_key)
  end
end
