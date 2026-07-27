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

upsert!(Garment, { account: zara, sku: "ZARA-TOP-03" },
        name: "Sage Ribbed Knit Top",
        category: "top",
        primary_color_hex: "#9CAF88",
        adaptive_friendly: true,
        image_url: "https://images.unsplash.com/photo-1521572163474-6864f9cf17ab?w=800",
        size_chart: { "S" => { "bust_min" => 80, "bust_max" => 90 },
                      "M" => { "bust_min" => 91, "bust_max" => 102 } })

# Accessories carry no size_chart — they clear the measurement filter for everyone.
upsert!(Garment, { account: zara, sku: "ZARA-SHOE-04" },
        name: "White Leather Sneakers",
        category: "shoes",
        primary_color_hex: "#F5F5F0",
        adaptive_friendly: true,
        image_url: "https://images.unsplash.com/photo-1549298916-b41d501d3772?w=800")

upsert!(Garment, { account: zara, sku: "ZARA-BAG-05" },
        name: "Tan Crossbody Bag",
        category: "bag",
        primary_color_hex: "#C19A6B",
        adaptive_friendly: true,
        image_url: "https://images.unsplash.com/photo-1591561954557-26941169b49e?w=800")

# 3b. Men's formalwear colour lab. Each tuxedo is anchored to one of the four
# seasonal palettes so a real face capture produces an observable, repeatable
# choice rather than four nearly identical black suits.
public_base = ENV.fetch("TOTALLOOK_PUBLIC_URL", "http://localhost:5000").delete_suffix("/")
tuxedo_sizes = {
  "38" => { "bust_min" => 88, "bust_max" => 96 },
  "40" => { "bust_min" => 96, "bust_max" => 104 },
  "42" => { "bust_min" => 104, "bust_max" => 112 },
  "44" => { "bust_min" => 112, "bust_max" => 120 }
}

upsert!(Garment, { account: zara, sku: "TUX-WINTER-01" },
        name: "Obsidian Peak-Lapel Tuxedo",
        category: "mens_tuxedo",
        primary_color_hex: "#111214",
        adaptive_friendly: true,
        image_url: "#{public_base}/tuxedos/obsidian-black.png",
        size_chart: tuxedo_sizes)

upsert!(Garment, { account: zara, sku: "TUX-SPRING-02" },
        name: "Warm Ivory Dinner Jacket",
        category: "mens_tuxedo",
        primary_color_hex: "#E8DDC7",
        adaptive_friendly: true,
        image_url: "#{public_base}/tuxedos/warm-ivory.png",
        size_chart: tuxedo_sizes)

upsert!(Garment, { account: zara, sku: "TUX-AUTUMN-03" },
        name: "Espresso Velvet Tuxedo",
        category: "mens_tuxedo",
        primary_color_hex: "#3A261F",
        adaptive_friendly: true,
        image_url: "#{public_base}/tuxedos/espresso-velvet.png",
        size_chart: tuxedo_sizes)

upsert!(Garment, { account: zara, sku: "TUX-SUMMER-04" },
        name: "Slate Blue Dinner Suit",
        category: "mens_tuxedo",
        primary_color_hex: "#596675",
        adaptive_friendly: true,
        image_url: "#{public_base}/tuxedos/slate-blue.png",
        size_chart: tuxedo_sizes)

# 4. Garments for Velvet & Co
upsert!(Garment, { account: velvet, sku: "VLT-COAT-01" },
        name: "Midnight Blue Wool Coat",
        category: "outerwear_luxury",
        primary_color_hex: "#191970",
        adaptive_friendly: true,
        image_url: "https://images.unsplash.com/photo-1539533018447-63fcce2678e3?w=800",
        size_chart: { "M" => { "bust_min" => 85, "bust_max" => 95 } })

upsert!(Garment, { account: velvet, sku: "VLT-BOOT-02" },
        name: "Black Heeled Boots",
        category: "shoes",
        primary_color_hex: "#1A1A1A",
        adaptive_friendly: false,
        image_url: "https://images.unsplash.com/photo-1543163521-1bf539c55dd2?w=800")

upsert!(Garment, { account: velvet, sku: "VLT-BAG-03" },
        name: "Cognac Structured Tote",
        category: "bag",
        primary_color_hex: "#8B4513",
        adaptive_friendly: true,
        image_url: "https://images.unsplash.com/photo-1584917865442-de89df76afd3?w=800")

upsert!(Garment, { account: velvet, sku: "VLT-SCARF-04" },
        name: "Ivory Silk Scarf",
        category: "scarf",
        primary_color_hex: "#EDE6D6",
        adaptive_friendly: true,
        image_url: "https://images.unsplash.com/photo-1520903920243-00d872a2d1c9?w=800")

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
puts "   - Zara Chic  (key_zara_demo_123):   #{zara.garments.count} garments — #{zara.garments.distinct.pluck(:category).sort.join(', ')}"
puts "   - Velvet & Co (key_velvet_demo_456): #{velvet.garments.count} garments — #{velvet.garments.distinct.pluck(:category).sort.join(', ')}"
