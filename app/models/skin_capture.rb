# frozen_string_literal: true

# A selfie and how it was obtained.
#
# The point is to stop treating every image as equally trustworthy. A photo
# taken through the JS Camera Kit has already passed the vendor's face-quality
# checks at capture time; an arbitrary URL handed to us over A2A has not. The
# pipeline can then react differently: a rejection on an attested capture is an
# anomaly worth surfacing, while a rejection on a raw URL is routine.
class SkinCapture < ApplicationRecord
  IMAGE_RETENTION = ENV.fetch("SENSITIVE_IMAGE_RETENTION_HOURS", "24").to_i.hours

  belongs_to :account
  belongs_to :consumer, optional: true
  has_many :skin_profiles, dependent: :nullify

  # A Camera Kit capture arrives as bytes from the browser, not as a URL the
  # analysis engine could fetch. Holding the blob lets us stream it straight to
  # the vendor without needing the image to be publicly reachable first.
  has_one_attached :image

  SOURCES  = %w[camera_kit upload url].freeze
  STATUSES = %w[validated unverified rejected analysed failed].freeze

  validates :source, inclusion: { in: SOURCES }
  validates :status, inclusion: { in: STATUSES }
  validate  :image_present
  after_create_commit :schedule_image_purge, if: -> { image.attached? }

  def image_present
    return if image_url.present? || image.attached?

    errors.add(:base, "needs an image_url or an attached image")
  end

  scope :attested, -> { where(source: "camera_kit", status: %w[validated analysed]) }

  # True when the capture carries a passing attestation from the Camera Kit.
  def attested?
    source == "camera_kit" && attestation.present? && attestation["passed"] == true
  end

  # What the vendor SDK checked before releasing the photo. Kept verbatim so a
  # disagreement between capture-time and analysis-time is diagnosable.
  def checks = (attestation || {})["checks"] || {}

  # The reason codes the Camera Kit flagged at capture time, in the same
  # vocabulary the analysis engine uses.
  def quality_issues = YouCam::FaceQuality.issues_from_checks(checks)

  # The SDK approved this photo and the engine then refused it.
  def contradicts?(engine_reason) = YouCam::FaceQuality.mismatch?(checks, engine_reason)

  # What the analysis path should read: the attached bytes when we have them,
  # the hosted URL otherwise.
  def analysable
    image.attached? ? image : image_url
  end

  def mark_analysed!(profile)
    update!(status: "analysed", analysed_at: Time.current,
            skin_profile_id: profile&.id)
  end

  def mark_failed!(reason:, strictness: nil)
    update!(status: "failed", failure_reason: reason.to_s,
            failure_strictness: strictness)
  end

  private

  def schedule_image_purge
    SensitiveImagePurgeJob.set(wait: IMAGE_RETENTION).perform_later(self.class.name, id)
  end
end
