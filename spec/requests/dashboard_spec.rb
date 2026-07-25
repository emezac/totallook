# frozen_string_literal: true

require "rails_helper"

# This spec asked for "/" and had been reading the public landing page ever
# since the routes changed — root is landing#index and the dashboard moved to
# /hub. It failed on the account name, and its second example passed only by
# coincidence: the landing page publishes a demo tenant's a2a_key, so the
# string it looked for happened to be on the page it was not meant to be on.
RSpec.describe "Mission Control Dashboard", type: :request do
  let!(:account) { Account.create!(name: "Zara Chic", slug: "zara-chic", a2a_key: "key_zara_demo") }

  it "renders" do
    get hub_path
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("TotalLook Engine")
  end

  it "shows the tenant it is scoped to" do
    get hub_path
    expect(response.body).to include("Zara Chic")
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
    expect(response.body).to include("Zara Chic")
  end
end

# The landing page publishes an a2a_key on purpose, to power the public
# playground. Its fallback did not: `find_by(slug: "zara-chic") || Account.first`
# meant that with no demo tenant seeded, a real store's credential — the one
# partners authenticate with — was rendered on a public page.
RSpec.describe "Landing playground credential", type: :request do
  it "publishes the designated demo tenant's key" do
    demo = Account.create!(name: "Demo", slug: LandingController::DEMO_SLUG,
                           a2a_key: "key_demo_public")

    get root_path
    expect(response.body).to include(demo.a2a_key)
  end

  it "publishes nothing when the demo tenant is not seeded" do
    real = Account.create!(name: "Real Store", slug: "real-store", a2a_key: "key_real_secret")

    get root_path

    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include(real.a2a_key)
  end
end
