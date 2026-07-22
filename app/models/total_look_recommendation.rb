# frozen_string_literal: true

class TotalLookRecommendation < ApplicationRecord
  belongs_to :account
  belongs_to :consumer
  belongs_to :garment
  belongs_to :skin_profile, optional: true
  belongs_to :vto_result, class_name: "VTOResult", optional: true

  validates :status, presence: true
end
