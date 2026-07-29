#!/usr/bin/env ruby
# frozen_string_literal: true

# TotalLook — Ruby A2A client demo (second example consumer).
#
#   ruby demo/ruby_client/demo.rb
#
# Env:
#   TOTALLOOK_URL  backend base URL (default http://localhost:5001)
#
# Tip: run the backend with YOUCAM_MODE=fake for instant, deterministic try-ons.

require_relative "total_look_client"

# ── tiny ANSI helpers ────────────────────────────────────────────────────────
NO_COLOR = !$stdout.tty? || ENV["NO_COLOR"]
def paint(s, code) = NO_COLOR ? s : "\e[#{code}m#{s}\e[0m"
def bold(s)  = paint(s, "1")
def dim(s)   = paint(s, "2")
def cyan(s)  = paint(s, "36")
def green(s) = paint(s, "32")
def yellow(s) = paint(s, "33")
def red(s)   = paint(s, "31")
def mag(s)   = paint(s, "35")

def rule = puts dim("─" * 66)
def step(n, title)
  puts
  puts "#{mag("§ #{n}")}  #{bold(title)}"
  rule
end

def show_result(res)
  if res.ok?
    yield res
  elsif res.status == 429
    puts red("  ⚠ quota reached") + dim(" — #{res['scope']} limit #{res['limit']}, retry in #{res['retry_after_seconds']}s")
  else
    puts red("  ✗ #{res['error'] || "HTTP #{res.status}"}")
  end
end

def fit_bar(conf)
  return "" unless conf
  filled = (conf * 20).round
  bar = ("█" * filled) + ("·" * (20 - filled))
  color = conf < 0.7 ? :yellow : :green
  "#{send(color, bar)} #{bold(format('%.2f', conf))}"
end

# ── the showcase ─────────────────────────────────────────────────────────────
BASE = ENV["TOTALLOOK_URL"] || "http://localhost:5001"
BODY = "#{BASE}/demo-assets/aurora-demo-body.png"

puts
puts bold(cyan("  T O T A L L O O K")) + dim("  ·  Ruby A2A client")
puts dim("  #{BASE}")

client = TotalLook::Client.new(base_url: BASE)

begin
  step(1, "Health")
  if client.healthy?
    puts green("  ✓ backend reachable")
  else
    puts red("  ✗ backend not reachable — start it with `bin/rails server -p 5001`")
    exit(1)
  end

  step(2, "Onboard a new store")
  reg = client.register(name: "Aurora Atelier (ruby demo)")
  show_result(reg) do |r|
    puts "  #{green('✓')} #{bold(r.dig('account', 'name'))} " + dim("(plan #{r.dig('account', 'plan')})")
    puts "  #{dim('a2a_key')}  #{cyan(r['a2a_key'])}"
  end

  step(3, "Register a men's formalwear catalogue")
  catalogue = [
    { sku: "TUX-DEMO-01", name: "Obsidian Demo Tuxedo", category: "cloth",
      image_url: "#{BASE}/tuxedos/obsidian-black.png", primary_color_hex: "#111214" },
    { sku: "TUX-DEMO-02", name: "Warm Ivory Dinner Jacket", category: "cloth",
      image_url: "#{BASE}/tuxedos/warm-ivory.png", primary_color_hex: "#E8DDC7" },
    { sku: "TUX-DEMO-03", name: "Espresso Velvet Tuxedo", category: "cloth",
      image_url: "#{BASE}/tuxedos/espresso-velvet.png", primary_color_hex: "#3A261F" },
    { sku: "TUX-DEMO-04", name: "Slate Blue Dinner Suit", category: "cloth",
      image_url: "#{BASE}/tuxedos/slate-blue.png", primary_color_hex: "#596675" }
  ]
  catalogue.each do |g|
    res = client.register_garment(**g)
    show_result(res) { puts "  #{green('✓')} #{g[:sku].ljust(14)} #{dim(g[:category].ljust(6))} #{g[:name]}" }
  end

  step(4, "Discover agents & capabilities")
  cards = client.agent_cards
  show_result(cards) do |c|
    c["agents"].each do |a|
      face = a["requires_face"] ? red("face") : green("no-face")
      puts "  • #{bold(a['id'].ljust(16))} #{dim(Array(a['input']).join(', '))}  [#{face}]"
    end
    puts dim("  VTO categories: ") + c["vto_categories"].join(" · ")
    q = c["quota"]
    puts dim("  Quota: ") + "#{q.dig('day', 'used')}/#{q.dig('day', 'limit')} today (#{q['plan']})" if q
  end

  step(5, "Face-less try-on — every category")
  catalogue.each do |g|
    res = client.tryon(garment_sku: g[:sku], body_photo_url: BODY, consumer_ref: "aurora_shopper")
    show_result(res) do |r|
      puts "  #{bold(r.dig('garment', 'name'))} " + dim("→ #{r['vto_category']}")
      puts "    fit  #{fit_bar(r['fit_confidence'])}"
      puts "    " + dim(r["vto_image_url"].to_s)
    end
  end

  step(6, "Total Look — full pipeline (fashion-only, no selfie)")
  look = client.total_look(body_photo_url: BODY, consumer_ref: "aurora_shopper")
  show_result(look) do |r|
    puts "  #{green('✓')} #{bold(r.dig('garment', 'name'))} " + dim("(#{r.dig('garment', 'sku')})")
    puts "    status #{yellow(r['status'])}  ·  skin analysed: #{r['skin_analyzed']}"
    puts "    #{dim('rationale')} #{r['rationale']}" if r["rationale"]
  end

  step(7, "Quota")
  u = client.usage
  show_result(u) do |r|
    d = r["day"]
    puts "  #{r['plan']}  ·  today #{bold("#{d['used']}/#{d['limit']}")} " + dim("(#{d['remaining']} left)")
  end

  puts
  puts green("  ✓ demo complete")
  puts
rescue TotalLook::Error => e
  puts
  puts red("  ✗ #{e.message}")
  exit(1)
end
