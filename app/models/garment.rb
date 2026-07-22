# frozen_string_literal: true

class Garment < ApplicationRecord
  belongs_to :account
  has_many :vto_results, class_name: "VTOResult", dependent: :destroy
  has_many :total_look_recommendations, dependent: :destroy

  validates :sku, :category, presence: true
  validates :sku, uniqueness: { scope: :account_id }
end
