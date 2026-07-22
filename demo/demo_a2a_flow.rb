# frozen_string_literal: true

require "net/http"
require "json"
require "uri"

BASE_URL = ENV.fetch("TOTALLOOK_URL", "http://localhost:3000")
A2A_KEY  = ENV.fetch("A2A_KEY", "key_zara_demo_123")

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

  res = Net::HTTP.start(uri.host, uri.port) do |http|
    http.request(req)
  end

  JSON.parse(res.body)
rescue StandardError => e
  puts "❌ HTTP Request Error: #{e.message}"
  nil
end

print_banner("1. Discovering Remote Agent Cards")

puts "📡 Sending request to POST /api/v1/a2a/agent_cards with X-A2A-Key: #{A2A_KEY}..."
cards_res = post_json("/api/v1/a2a/agent_cards")

if cards_res && cards_res["agents"]
  puts "✅ Agent Cards Discovered for Account: #{cards_res.dig('account', 'name')}"
  cards_res["agents"].each do |agent|
    puts "   • [Agent] #{agent['name']} (#{agent['id']}) -> Inputs: #{agent['input'].join(', ')}"
  end
else
  puts "⚠️ Could not retrieve agent cards."
end

print_banner("2. Invoking TotalLookCoordinatorAgent via A2A")

payload = {
  consumer_ref: "client_sofia_101",
  selfie_url: "https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=800",
  body_photo_url: "https://images.unsplash.com/photo-1515886657613-9f3515b0c78f?w=800"
}

puts "🚀 Invoking POST /api/v1/a2a/invoke..."
invoke_res = post_json("/api/v1/a2a/invoke", payload)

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
