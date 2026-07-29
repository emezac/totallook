# frozen_string_literal: true

require "rails_helper"

# "Virtual try-on" is three different APIs wearing one name. The routing table
# was wrong in five of eleven categories, and every one of those was a live
# failure rather than a degraded result:
#
#   necklace/watch/bracelet → posted to a path that answers 404
#   hat/scarf               → omitted a gender the API requires
#
# Read from the live API by posting an empty body to each endpoint, which lists
# its required properties without creating a task.
RSpec.describe "Virtual try-on routing" do
  def payload_for(category)
    client = YouCam::RealClient.allocate
    cfg    = YouCam.vto_config(category)
    client.send(:vto_payload, cfg, "https://e.com/p.jpg", "https://e.com/g.jpg", nil)
  end

  describe "apparel — cloth-v3" do
    it "always sends the garment_category the endpoint requires" do
      %w[cloth top bottom dress auto].each do |category|
        expect(YouCam.vto_config(category)[:feature]).to eq("cloth-v3")
        expect(payload_for(category)).to include(:garment_category)
      end
    end

    it "only uses values from the documented enum" do
      allowed = %w[full_body lower_body upper_body shoes auto]
      %w[cloth top bottom dress auto].each do |category|
        expect(allowed).to include(payload_for(category)[:garment_category])
      end
    end

    it "does not send a gender cloth-v3 has no field for" do
      expect(payload_for("cloth")).not_to include(:gender)
    end

    it "uploads a localhost garment and sends its Perfect Corp file id" do
      client = YouCam::RealClient.allocate
      allow(client).to receive(:upload_from_url)
        .with("cloth-v3", "http://localhost:5000/tuxedos/espresso-velvet.png")
        .and_return("perfect-garment-file-id")

      payload = client.send(
        :vto_payload,
        YouCam.vto_config("cloth"),
        "https://cdn.store.example/customer.jpg",
        "http://localhost:5000/tuxedos/espresso-velvet.png",
        nil
      )

      expect(payload).to include(
        src_file_url: "https://cdn.store.example/customer.jpg",
        ref_file_id: "perfect-garment-file-id"
      )
      expect(payload).not_to include(:ref_file_url)
    end

    it "treats loopback and private network addresses as upload-only" do
      client = YouCam::RealClient.allocate

      expect(client.send(:remotely_fetchable_url?, "http://127.0.0.1/a.png")).to be(false)
      expect(client.send(:remotely_fetchable_url?, "http://192.168.1.20/a.png")).to be(false)
      expect(client.send(:remotely_fetchable_url?, "https://cdn.store.example/a.png")).to be(true)
    end

    it "reads a multipart browser upload for the Perfect Corp File API" do
      upload = Rack::Test::UploadedFile.new(
        Rails.root.join("public/tuxedos/obsidian-black.png"),
        "image/png"
      )
      client = YouCam::RealClient.allocate

      bytes, content_type, file_name = client.send(:source_bytes, upload)

      expect(bytes).to start_with("\x89PNG".b)
      expect(content_type).to eq("image/png")
      expect(file_name).to eq("obsidian-black.png")
    end
  end

  describe "accessories — the endpoints that require gender" do
    # The API asks for gender on all four, not just shoes and bag as the table
    # used to assume.
    it "sends gender for every endpoint that demands it" do
      %w[shoes bag hat scarf].each do |category|
        expect(payload_for(category)).to include(:gender), "#{category} must send gender"
      end
    end

    it "preserves explicit male gender for the judged footwear demo" do
      client = YouCam::RealClient.allocate
      payload = client.send(
        :vto_payload,
        YouCam.vto_config("shoes"),
        "https://e.com/male-body.png",
        "https://e.com/oxford-shoes.png",
        "male"
      )

      expect(payload).to include(gender: "male")
    end
  end

  describe "jewellery — the 2d-vto envelope" do
    it "routes to 2d-vto rather than the bare path that 404s" do
      %w[necklace watch bracelet earring].each do |category|
        expect(YouCam.vto_config(category)[:feature]).to start_with("2d-vto/")
      end
    end

    # Both halves are required. The envelope does not replace the flat keys —
    # it references them, which is what lets each piece carry its own settings.
    it "sends the flat file keys and an envelope pointing at them" do
      payload = payload_for("necklace")

      expect(payload).to eq(
        src_file_url:  "https://e.com/p.jpg",
        ref_file_urls: ["https://e.com/g.jpg"],
        source_info:   { name: "https://e.com/p.jpg" },
        object_infos:  [{ name: "https://e.com/g.jpg" }]
      )
    end

    # "name" is the url or File ID, per the OpenAPI schema — not a label.
    it "names each half by the file it refers to" do
      %w[necklace watch bracelet earring].each do |category|
        payload = payload_for(category)
        expect(payload[:source_info][:name]).to eq(payload[:src_file_url])
        expect(payload[:object_infos].first[:name]).to eq(payload[:ref_file_urls].first)
      end
    end

    # A list: these engines place several pieces in one call, each with its own
    # parameter block.
    it "keeps object_infos a list" do
      expect(payload_for("bracelet")[:object_infos]).to be_an(Array)
    end

    it "sends every key the endpoint requires" do
      expect(payload_for("bracelet").keys)
        .to contain_exactly(:src_file_url, :ref_file_urls, :source_info, :object_infos)
    end
  end

  describe "an unmapped garment" do
    it "still resolves to a real endpoint" do
      cfg = YouCam.vto_config("something we have never seen")
      expect(cfg[:feature]).to eq("cloth-v3")
      expect(cfg[:garment_category]).to be_present
    end
  end
end
