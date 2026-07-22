# frozen_string_literal: true

class Account < ApplicationRecord
  has_many :users, dependent: :destroy
  has_many :consumers, dependent: :destroy
  has_many :garments, dependent: :destroy
  has_many :total_look_recommendations, dependent: :destroy

  validates :name, :slug, :a2a_key, presence: true
  validates :slug, :a2a_key, uniqueness: true
end
