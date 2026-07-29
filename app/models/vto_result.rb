# frozen_string_literal: true

require "open-uri"

class VTOResult < ApplicationRecord
  self.table_name = "vto_results"

  belongs_to :consumer
  belongs_to :garment
  has_many :total_look_recommendations, dependent: :nullify

  # The engine hands back a pre-signed S3 link that expires in TWO HOURS
  # (X-Amz-Expires=7200, and the OpenAPI says so outright). Storing only that
  # url meant every try-on image in the app — the landing page, the dashboard,
  # the traceability trail, and whatever partners fetched over A2A — turned
  # into a broken image two hours after it was generated.
  #
  # So the bytes are kept. The url is retained as provenance: it says where the
  # image came from, not where to find it.
  has_one_attached :image

  validates :try_on_image_url, presence: true

  RESULT_URL_TTL = 2.hours
  IMAGE_RETENTION = ENV.fetch("SENSITIVE_IMAGE_RETENTION_HOURS", "24").to_i.hours

  # What a view or an API response should actually render.
  def displayable_image
    image.attached? ? image : try_on_image_url
  end

  # True while the engine's own link can still be expected to work.
  def source_url_live? = created_at.nil? || created_at > RESULT_URL_TTL.ago

  # Pulls the result down while its link is still valid. Never fatal: a stored
  # try-on with a stale url is worse than one without bytes, but losing the
  # record entirely is worse than both.
  def capture_image!
    return false if image.attached? || try_on_image_url.blank?

    downloaded = URI.parse(try_on_image_url).open("rb", read_timeout: 30)
    image.attach(io: downloaded, filename: "vto-#{id}.jpg", content_type: "image/jpeg")
    SensitiveImagePurgeJob.set(wait: IMAGE_RETENTION).perform_later(self.class.name, id)
    true
  rescue StandardError => e
    Rails.logger.warn("[VTOResult] could not store try-on image #{id}: #{e.class}: #{e.message}")
    false
  end
end
