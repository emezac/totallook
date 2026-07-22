# frozen_string_literal: true

class SkinProfile < ApplicationRecord
  belongs_to :consumer
  has_many :total_look_recommendations, dependent: :nullify

  validates :undertone, :seasonal_palette, presence: true
end
