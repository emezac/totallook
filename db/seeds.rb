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
# Rename the original third-party-branded demo tenant in place so existing
# development databases keep their runs and recommendations.
legacy_account = Account.find_by(slug: "zara-chic")
if legacy_account && !Account.exists?(slug: "aurora-atelier")
  legacy_account.update!(
    slug: "aurora-atelier",
    name: "Aurora Atelier",
    a2a_key: "key_aurora_demo_123"
  )
end

aurora = upsert!(Account, { slug: "aurora-atelier" },
               name: "Aurora Atelier", plan: "enterprise", a2a_key: "key_aurora_demo_123")

velvet = upsert!(Account, { slug: "velvet-co" },
                 name: "Velvet & Co", plan: "pro", a2a_key: "key_velvet_demo_456")

# 2. Users
User.find_by(email: "stylist@zarachic.com")&.update!(email: "stylist@aurora.example")
User.find_or_create_by!(email: "stylist@aurora.example") do |u|
  u.password = "s3cure-pass-123!"
  u.account = aurora
end

User.find_or_create_by!(email: "stylist@velvet.com") do |u|
  u.password = "s3cure-pass-123!"
  u.account = velvet
end

# 3. Men's formalwear colour lab. Each tuxedo is anchored to one of the four
# seasonal palettes so a real face capture produces an observable, repeatable
# choice rather than four nearly identical black suits. This judged catalog is
# intentionally male-only. The Oxford shoe is kept as a separate direct-VTO
# lab item; the full-look pipeline requests the mens_tuxedos collection and
# therefore cannot accidentally recommend footwear as clothing.
public_base = ENV.fetch("TOTALLOOK_PUBLIC_URL", "http://localhost:5001").delete_suffix("/")
tuxedo_sizes = {
  "38" => { "bust_min" => 88, "bust_max" => 96 },
  "40" => { "bust_min" => 96, "bust_max" => 104 },
  "42" => { "bust_min" => 104, "bust_max" => 112 },
  "44" => { "bust_min" => 112, "bust_max" => 120 }
}

upsert!(Garment, { account: aurora, sku: "TUX-WINTER-01" },
        name: "Obsidian Peak-Lapel Tuxedo",
        category: "mens_tuxedo",
        primary_color_hex: "#111214",
        adaptive_friendly: true,
        image_url: "#{public_base}/tuxedos/obsidian-black.png",
        size_chart: tuxedo_sizes)

upsert!(Garment, { account: aurora, sku: "TUX-SPRING-02" },
        name: "Warm Ivory Dinner Jacket",
        category: "mens_tuxedo",
        primary_color_hex: "#E8DDC7",
        adaptive_friendly: true,
        image_url: "#{public_base}/tuxedos/warm-ivory.png",
        size_chart: tuxedo_sizes)

upsert!(Garment, { account: aurora, sku: "TUX-AUTUMN-03" },
        name: "Espresso Velvet Tuxedo",
        category: "mens_tuxedo",
        primary_color_hex: "#3A261F",
        adaptive_friendly: true,
        image_url: "#{public_base}/tuxedos/espresso-velvet.png",
        size_chart: tuxedo_sizes)

upsert!(Garment, { account: aurora, sku: "TUX-SUMMER-04" },
        name: "Slate Blue Dinner Suit",
        category: "mens_tuxedo",
        primary_color_hex: "#596675",
        adaptive_friendly: true,
        image_url: "#{public_base}/tuxedos/slate-blue.png",
        size_chart: tuxedo_sizes)

upsert!(Garment, { account: aurora, sku: "SHOE-MENS-01" },
        name: "Black Cap-Toe Oxford Shoes",
        category: "shoes",
        primary_color_hex: "#111214",
        adaptive_friendly: true,
        image_url: "#{public_base}/footwear/black-cap-toe-oxfords.png")

aurora.garments.where.not(sku: %w[
  TUX-WINTER-01 TUX-SPRING-02 TUX-AUTUMN-03 TUX-SUMMER-04 SHOE-MENS-01
]).destroy_all

# 4. Velvet & Co is the HITL example and also uses owned men's formalwear.
upsert!(Garment, { account: velvet, sku: "VLT-FORMAL-01" },
        name: "Midnight Slate Luxury Dinner Suit",
        category: "outerwear_luxury",
        primary_color_hex: "#35445A",
        adaptive_friendly: true,
        image_url: "#{public_base}/tuxedos/slate-blue.png",
        size_chart: tuxedo_sizes)

upsert!(Garment, { account: velvet, sku: "VLT-FORMAL-02" },
        name: "Espresso Velvet Luxury Tuxedo",
        category: "outerwear_luxury",
        primary_color_hex: "#261812",
        adaptive_friendly: true,
        image_url: "#{public_base}/tuxedos/espresso-velvet.png",
        size_chart: tuxedo_sizes)

velvet.garments.where.not(sku: %w[VLT-FORMAL-01 VLT-FORMAL-02]).destroy_all

# 5. Consumers
upsert!(Consumer, { account: aurora, external_ref: "client_mateo_101" },
        fit_preference: "regular",
        adaptive_needs: true,
        body_measurements: { "bust" => 100, "waist" => 84 })

upsert!(Consumer, { account: velvet, external_ref: "client_marcus_202" },
        fit_preference: "slim",
        adaptive_needs: false,
        body_measurements: { "bust" => 102, "waist" => 86 })

# Runtime shopper sessions carry auditable skin captures, recommendations and
# try-on results. Re-seeding updates the two presets but deliberately preserves
# those sessions; deleting them here would either erase history or violate the
# capture foreign key.

puts "Seeds loaded successfully."
puts "   - Aurora Atelier  (key_aurora_demo_123):   #{aurora.garments.count} garments — #{aurora.garments.distinct.pluck(:category).sort.join(', ')}"
puts "   - Velvet & Co (key_velvet_demo_456): #{velvet.garments.count} garments — #{velvet.garments.distinct.pluck(:category).sort.join(', ')}"
