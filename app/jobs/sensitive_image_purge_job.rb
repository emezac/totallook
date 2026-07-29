# frozen_string_literal: true

# Removes shopper image bytes after the configured demo retention window while
# preserving non-image audit metadata. Only these two record types are accepted;
# the job cannot be used as an arbitrary constantization endpoint.
class SensitiveImagePurgeJob < ApplicationJob
  queue_as :default

  ALLOWED_RECORDS = {
    "SkinCapture" => SkinCapture,
    "VTOResult" => VTOResult
  }.freeze

  def perform(record_type, record_id)
    record = ALLOWED_RECORDS.fetch(record_type).find_by(id: record_id)
    record&.image&.purge if record&.image&.attached?
  end
end
