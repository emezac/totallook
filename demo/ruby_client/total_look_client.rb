# frozen_string_literal: true

require "net/http"
require "json"
require "uri"
require "delegate"

# A dependency-free Ruby client for the TotalLook A2A API — the second example
# consumer (after the Google ADK / Python one). Mirrors the same surface: store
# onboarding, catalogue registration, multi-category face-less try-on, the full
# Total Look pipeline, and per-store quota.
#
#   client = TotalLook::Client.new(base_url: "http://localhost:5001")
#   client.register(name: "Aurora Atelier")   # sets client.a2a_key
#   client.register_garment(sku: "AUR-DRS-01", category: "dress", image_url: "…")
#   client.tryon(garment_sku: "AUR-DRS-01", body_photo_url: "…")
module TotalLook
  class Error < StandardError
    attr_reader :status, :body

    def initialize(message, status: nil, body: nil)
      @status = status
      @body = body
      super(message)
    end
  end

  # A parsed API response: behaves like the JSON hash, plus #status / #ok?.
  class Response < SimpleDelegator
    attr_reader :status

    def initialize(hash, status)
      @status = status
      super(hash)
    end

    def ok? = status.between?(200, 299)
  end

  class Client
    USER_AGENT = "TotalLook-Ruby-Client/1.0"

    attr_accessor :a2a_key
    attr_reader :base_url

    def initialize(base_url: ENV["TOTALLOOK_URL"] || "http://localhost:5001", a2a_key: ENV["A2A_KEY"])
      @base_url = base_url.chomp("/")
      @a2a_key = a2a_key
    end

    # GET /up — true when the backend is reachable.
    def healthy?
      code = get_code("/up")
      !code.nil? && code < 500
    end

    # POST /api/v1/a2a/register — self-service onboarding. Stores the issued key.
    def register(name:, plan: nil)
      res = post("/api/v1/a2a/register", { name: name, plan: plan }.compact, auth: false)
      @a2a_key = res["a2a_key"] if res["a2a_key"]
      res
    end

    # POST /api/v1/a2a/agent_cards — discovery (agents, vto_categories, quota).
    def agent_cards = post("/api/v1/a2a/agent_cards", {})

    # POST /api/v1/a2a/garments — add/update a catalogue item.
    def register_garment(sku:, name: nil, category: "apparel", image_url: nil,
                         primary_color_hex: nil, adaptive_friendly: nil, size_chart: nil)
      post("/api/v1/a2a/garments", {
        sku: sku, name: name, category: category, image_url: image_url,
        primary_color_hex: primary_color_hex, adaptive_friendly: adaptive_friendly,
        size_chart: size_chart
      }.compact)
    end

    # POST /api/v1/a2a/tryon — face-less virtual try-on (by SKU or image URL).
    def tryon(body_photo_url:, garment_sku: nil, garment_image_url: nil,
              category: nil, consumer_ref: nil, gender: nil)
      post("/api/v1/a2a/tryon", {
        body_photo_url: body_photo_url, garment_sku: garment_sku,
        garment_image_url: garment_image_url, category: category,
        consumer_ref: consumer_ref, gender: gender
      }.compact)
    end

    # POST /api/v1/a2a/invoke — full Total Look pipeline (selfie optional).
    def total_look(body_photo_url:, selfie_url: nil, consumer_ref: nil)
      post("/api/v1/a2a/invoke", {
        body_photo_url: body_photo_url, selfie_url: selfie_url, consumer_ref: consumer_ref
      }.compact)
    end

    # POST /api/v1/a2a/usage — read-only quota snapshot.
    def usage = post("/api/v1/a2a/usage", {})

    private

    def headers(auth)
      h = {
        "Content-Type" => "application/json",
        "Accept" => "application/json",
        "User-Agent" => USER_AGENT
      }
      h["X-A2A-Key"] = @a2a_key if auth && @a2a_key
      h
    end

    def post(path, body, auth: true)
      uri = URI("#{@base_url}#{path}")
      req = Net::HTTP::Post.new(uri, headers(auth))
      req.body = body.to_json
      deliver(uri, req)
    end

    def get_code(path)
      uri = URI("#{@base_url}#{path}")
      http(uri).request(Net::HTTP::Get.new(uri, headers(false))).code.to_i
    rescue StandardError
      nil
    end

    def deliver(uri, req)
      res = http(uri).request(req)
      status = res.code.to_i
      hash =
        if res["content-type"].to_s.include?("json")
          JSON.parse(res.body) rescue {}
        else
          { "error" => "Non-JSON response (HTTP #{status})" }
        end
      Response.new(hash, status)
    rescue Errno::ECONNREFUSED
      raise Error.new("Cannot reach TotalLook at #{@base_url}. Is the app running?")
    rescue Net::OpenTimeout, Net::ReadTimeout
      raise Error.new("TotalLook request timed out (#{uri.path}).")
    end

    def http(uri)
      h = Net::HTTP.new(uri.host, uri.port)
      h.use_ssl = uri.scheme == "https"
      h.open_timeout = 10
      h.read_timeout = 210 # real YouCam try-on can take a while
      h
    end
  end
end
