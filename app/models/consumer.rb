# frozen_string_literal: true

class Consumer < ApplicationRecord
  belongs_to :account
  has_many :skin_profiles, dependent: :destroy
  has_many :vto_results, class_name: "VTOResult", dependent: :destroy
  has_many :total_look_recommendations, dependent: :destroy

  validates :external_ref, presence: true
end
