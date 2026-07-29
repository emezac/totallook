# frozen_string_literal: true

require "rails_helper"

# The engine returns a pre-signed S3 link with X-Amz-Expires=7200. Storing only
# that url meant every try-on image in the app — the landing page, the
# dashboard, the traceability trail, and anything a partner fetched over A2A —
# became a broken image two hours after it was generated.
RSpec.describe VTOResult do
  let(:account)  { Account.create!(name: "Aurora Atelier", slug: "aurora-#{SecureRandom.hex(3)}", a2a_key: "k#{SecureRandom.hex(4)}") }
  let(:consumer) { Consumer.create!(account: account, external_ref: "c#{SecureRandom.hex(3)}") }
  let(:garment)  { Garment.create!(account: account, sku: "SKU-1", name: "Dress", category: "dress", image_url: "https://e.com/d.jpg") }

  def result
    described_class.create!(consumer: consumer, garment: garment,
                            try_on_image_url: "https://yce-us.s3.amazonaws.com/r.jpg?X-Amz-Expires=7200")
  end

  def attach!(vto)
    vto.image.attach(io: StringIO.new("bytes"), filename: "v.jpg", content_type: "image/jpeg")
  end

  it "keeps the bytes so the image outlives the link" do
    vto = result
    allow_any_instance_of(URI::HTTPS).to receive(:open).and_return(StringIO.new("jpeg-bytes"))

    expect(vto.capture_image!).to be(true)
    expect(vto.image).to be_attached
    expect(vto.image.download).to eq("jpeg-bytes")
  end

  it "renders the stored copy once it has one" do
    vto = result
    attach!(vto)

    expect(vto.displayable_image).to eq(vto.image)
  end

  it "falls back to the engine's link when the download never happened" do
    expect(result.displayable_image).to be_a(String)
  end

  # Losing the picture is bad. Losing the try-on record because a download
  # timed out is worse.
  it "does not lose the record when the download fails" do
    vto = result
    allow_any_instance_of(URI::HTTPS).to receive(:open).and_raise(Errno::ETIMEDOUT)

    expect(vto.capture_image!).to be(false)
    expect(vto.reload).to be_persisted
    expect(vto.try_on_image_url).to be_present
  end

  it "does not fetch twice" do
    vto = result
    attach!(vto)
    expect_any_instance_of(URI::HTTPS).not_to receive(:open)

    expect(vto.capture_image!).to be(false)
  end

  describe "the engine's own link" do
    it "is live only inside its two-hour window" do
      expect(result).to be_source_url_live

      stale = result
      stale.update_column(:created_at, 3.hours.ago)
      expect(stale.reload).not_to be_source_url_live
    end
  end
end
