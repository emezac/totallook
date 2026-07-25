# frozen_string_literal: true

class Account < ApplicationRecord
  has_many :skin_captures, dependent: :destroy
  has_many :users, dependent: :destroy
  has_many :consumers, dependent: :destroy
  has_many :garments, dependent: :destroy
  has_many :total_look_recommendations, dependent: :destroy
  has_many :api_usage_counters, dependent: :delete_all

  validates :name, :slug, :a2a_key, presence: true
  validates :slug, :a2a_key, uniqueness: true
end
