# frozen_string_literal: true

require "rails_helper"

# The engine's link expires in two hours, so the bytes have to be kept — but
# downloading inline put that on the shopper's request. Out of band works only
# because displayable_image falls back to the engine's url for exactly the
# window this job has to run in.
RSpec.describe VTOImageCaptureJob do
  let(:account)  { Account.create!(name: "Aurora", slug: "z-#{SecureRandom.hex(3)}", a2a_key: "k#{SecureRandom.hex(4)}") }
  let(:consumer) { Consumer.create!(account: account, external_ref: "c#{SecureRandom.hex(3)}") }
  let(:garment)  { Garment.create!(account: account, sku: "S1", name: "Coat", category: "top", image_url: "https://e.com/g.jpg") }

  let(:vto) do
    VTOResult.create!(consumer: consumer, garment: garment,
                      try_on_image_url: "https://yce-us.s3.amazonaws.com/r.jpg?X-Amz-Expires=7200")
  end

  it "stores the bytes" do
    allow_any_instance_of(URI::HTTPS).to receive(:open).and_return(StringIO.new("jpeg"))

    described_class.perform_now(vto.id)

    expect(vto.reload.image).to be_attached
  end

  # The shopper is never blocked on it: until the job lands, the engine's own
  # link is what gets rendered, and it is valid for the whole window.
  it "leaves a usable image available before it runs" do
    expect(vto.displayable_image).to eq(vto.try_on_image_url)
    expect(vto).to be_source_url_live
  end

  it "does not re-download what it already has" do
    vto.image.attach(io: StringIO.new("bytes"), filename: "v.jpg", content_type: "image/jpeg")
    expect_any_instance_of(URI::HTTPS).not_to receive(:open)

    described_class.perform_now(vto.id)
  end

  # Past the window the link is dead and retrying only burns attempts.
  it "gives up once the engine's link has expired" do
    vto.update_column(:created_at, 3.hours.ago)
    expect_any_instance_of(URI::HTTPS).not_to receive(:open)

    described_class.perform_now(vto.id)

    expect(vto.reload.image).not_to be_attached
    expect(vto.try_on_image_url).to be_present
  end

  it "shrugs off a deleted record" do
    expect { described_class.perform_now(0) }.not_to raise_error
  end
end

RSpec.describe StylingVTOAgent, "image capture" do
  let(:account)  { Account.create!(name: "Aurora", slug: "z-#{SecureRandom.hex(3)}", a2a_key: "k#{SecureRandom.hex(4)}") }
  let(:consumer) { Consumer.create!(account: account, external_ref: "c#{SecureRandom.hex(3)}") }
  let(:garment)  { Garment.create!(account: account, sku: "S1", name: "Coat", category: "top", image_url: "https://e.com/g.jpg") }

  # The whole point of the change: no download on the request path.
  it "enqueues the capture instead of downloading during the try-on" do
    expect_any_instance_of(URI::HTTPS).not_to receive(:open)

    expect {
      Agentkit.with_context(Agentkit::Context.new(account: account)) do
        described_class.new.call(consumer, garment, body_photo_url: "https://e.com/b.jpg")
      end
    }.to have_enqueued_job(VTOImageCaptureJob)
  end
end
