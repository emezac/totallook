# frozen_string_literal: true

# Seeds are idempotent AND authoritative: re-running them updates the
# attributes of existing demo records instead of silently keeping stale values.

puts "Loading TotalLook Engine seeds..."

def upsert!(klass, find_by, attributes)
  record = klass.find_or_initialize_by(find_by)
  record.assign_attributes(attributes)
  record.save!
  record
end

# 1. Accounts
zara = upsert!(Account, { slug: "zara-chic" },
               name: "Zara Chic", plan: "enterprise", a2a_key: "key_zara_demo_123")

velvet = upsert!(Account, { slug: "velvet-co" },
                 name: "Velvet & Co", plan: "pro", a2a_key: "key_velvet_demo_456")

# 2. Users
User.find_or_create_by!(email: "stylist@zarachic.com") do |u|
  u.password = "s3cure-pass-123!"
  u.account = zara
end

User.find_or_create_by!(email: "stylist@velvet.com") do |u|
  u.password = "s3cure-pass-123!"
  u.account = velvet
end

# 3. Garments for Zara Chic
upsert!(Garment, { account: zara, sku: "ZARA-DRS-01" },
        name: "Coral Summer Dress",
        category: "dress",
        primary_color_hex: "#FF7F50",
        adaptive_friendly: true,
        image_url: "https://images.unsplash.com/photo-1572804013309-59a88b7e92f1?w=800",
        size_chart: { "S" => { "bust_min" => 80, "bust_max" => 90 },
                      "M" => { "bust_min" => 91, "bust_max" => 102 } })

upsert!(Garment, { account: zara, sku: "ZARA-JKT-02" },
        name: "Warm Brown Leather Jacket",
        category: "jacket",
        primary_color_hex: "#8B4513",
        adaptive_friendly: false,
        image_url: "https://images.unsplash.com/photo-1551028719-00167b16eac5?w=800",
        size_chart: { "M" => { "bust_min" => 88, "bust_max" => 98 } })

# 4. Garments for Velvet & Co
upsert!(Garment, { account: velvet, sku: "VLT-COAT-01" },
        name: "Midnight Blue Wool Coat",
        category: "outerwear_luxury",
        primary_color_hex: "#191970",
        adaptive_friendly: true,
        image_url: "https://images.unsplash.com/photo-1539533018447-63fcce2678e3?w=800",
        size_chart: { "M" => { "bust_min" => 85, "bust_max" => 95 } })

# 5. Consumers
upsert!(Consumer, { account: zara, external_ref: "client_sofia_101" },
        fit_preference: "regular",
        adaptive_needs: true,
        body_measurements: { "bust" => 92, "waist" => 74 })

upsert!(Consumer, { account: velvet, external_ref: "client_elena_202" },
        fit_preference: "slim",
        adaptive_needs: false,
        body_measurements: { "bust" => 88, "waist" => 68 })

puts "Seeds loaded successfully."
puts "   - Zara Chic Key: key_zara_demo_123"
puts "   - Velvet & Co Key: key_velvet_demo_456"
