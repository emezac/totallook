# frozen_string_literal: true

class VTOResult < ApplicationRecord
  self.table_name = "vto_results"

  belongs_to :consumer
  belongs_to :garment
  has_many :total_look_recommendations, dependent: :nullify

  validates :try_on_image_url, presence: true
end
