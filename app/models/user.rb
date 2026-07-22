# frozen_string_literal: true

class User < ApplicationRecord
  has_secure_password

  belongs_to :account, optional: true

  validates :email, presence: true, uniqueness: true
end
