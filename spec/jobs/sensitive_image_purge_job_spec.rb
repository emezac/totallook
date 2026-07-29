# frozen_string_literal: true

require "rails_helper"

RSpec.describe SensitiveImagePurgeJob, type: :job do
  it "purges stored capture bytes while preserving the audit record" do
    account = Account.create!(
      name: "Aurora Atelier",
      slug: "purge-#{SecureRandom.hex(4)}",
      a2a_key: "key_#{SecureRandom.hex(8)}"
    )
    capture = account.skin_captures.new(source: "upload", status: "unverified")
    capture.image.attach(
      io: StringIO.new("synthetic image bytes"),
      filename: "demo.jpg",
      content_type: "image/jpeg"
    )
    capture.save!

    described_class.perform_now("SkinCapture", capture.id)

    expect(capture.reload).to be_persisted
    expect(capture.image).not_to be_attached
  end

  it "rejects arbitrary record classes" do
    expect {
      described_class.perform_now("Account", 1)
    }.to raise_error(KeyError)
  end
end
