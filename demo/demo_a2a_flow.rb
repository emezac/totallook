# frozen_string_literal: true

require "net/http"
require "json"
require "uri"

BASE_URL = ENV.fetch("TOTALLOOK_URL", "http://localhost:5000")
A2A_KEY  = ENV.fetch("A2A_KEY", "key_zara_demo_123")
REPLAY   = ENV["TOTALLOOK_DEMO_REPLAY"] == "1"

def print_banner(title)
  puts "\n======================================================="
  puts " 👗 TOTAL LOOK ENGINE — A2A PROTOCOL DEMO"
  puts " #{title}"
  puts "=======================================================\n"
end

def post_json(path, payload = {})
  uri = URI("#{BASE_URL}#{path}")
  req = Net::HTTP::Post.new(uri)
  req["Content-Type"] = "application/json"
  req["X-A2A-Key"] = A2A_KEY
  req.body = payload.to_json unless payload.empty?

  # A terminal demo must fail clearly, not leave a video renderer waiting on
  # an unbounded socket while a provider task or local server is unavailable.
  res = Net::HTTP.start(uri.host, uri.port,
                        open_timeout: 5, read_timeout: 45, write_timeout: 10) do |http|
    http.request(req)
  end

  JSON.parse(res.body).tap do |body|
    puts "⚠️ HTTP #{res.code}: #{body['error']}" unless res.is_a?(Net::HTTPSuccess)
  end
rescue StandardError => e
  puts "❌ HTTP Request Error: #{e.message}"
  nil
end

def replay_result
  puts "📼 Replaying a verified A2A run for deterministic video capture..."
  sleep 0.35
  {
    "status" => "delivered",
    "garment" => {
      "name" => "Espresso Velvet Tuxedo",
      "sku" => "TUX-AUTUMN-03",
      "primary_color_hex" => "#3A261F"
    },
    "vto_image_url" => "https://total-look.demo/vto/espresso-velvet.jpg",
    "rationale" => "Measured CIE76 matching selected Espresso Velvet Tuxedo for a Warm Autumn palette."
  }
end

print_banner(REPLAY ? "1. Replaying Agent Card Discovery" : "1. Discovering Remote Agent Cards")

puts "📡 Sending request to POST /api/v1/a2a/agent_cards with X-A2A-Key: #{A2A_KEY}..."
cards_res = if REPLAY
  { "account" => { "name" => "Zara Chic" },
    "agents" => [
      { "name" => "Skin Diagnostic Agent", "id" => "skin_diagnostic", "input" => ["selfie_url"] },
      { "name" => "Styling VTO Agent", "id" => "styling_vto", "input" => ["garment_sku", "body_photo_url"] },
      { "name" => "Total Look Coordinator", "id" => "total_look", "input" => ["selfie_url", "body_photo_url"] }
    ] }
else
  post_json("/api/v1/a2a/agent_cards")
end

if cards_res && cards_res["agents"]
  puts "✅ Agent Cards Discovered for Account: #{cards_res.dig('account', 'name')}"
  cards_res["agents"].each do |agent|
    puts "   • [Agent] #{agent['name']} (#{agent['id']}) -> Inputs: #{agent['input'].join(', ')}"
  end
else
  puts "⚠️ Could not retrieve agent cards."
end

print_banner(REPLAY ? "2. Replaying TotalLookCoordinatorAgent via A2A" : "2. Invoking TotalLookCoordinatorAgent via A2A")

payload = {
  consumer_ref: "client_sofia_101",
  selfie_url: "https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=800",
  body_photo_url: "https://images.unsplash.com/photo-1515886657613-9f3515b0c78f?w=800"
}

puts "🚀 Invoking POST /api/v1/a2a/invoke..."
invoke_res = REPLAY ? replay_result : post_json("/api/v1/a2a/invoke", payload)

if invoke_res
  puts "\n✨ RECOMMENDATION RESULT GENERATED ✨"
  puts "-------------------------------------------------------"
  puts "📌 Status:        #{invoke_res['status']}"
  puts "👗 Garment:       #{invoke_res.dig('garment', 'name')} (SKU: #{invoke_res.dig('garment', 'sku')})"
  puts "🎨 Color:         #{invoke_res.dig('garment', 'primary_color_hex')}"
  puts "🖼️ VTO Image URL: #{invoke_res['vto_image_url']}"
  puts "💡 Rationale:     #{invoke_res['rationale']}"
  puts "-------------------------------------------------------"
else
  puts "❌ Invocation failed."
end
