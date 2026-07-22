# frozen_string_literal: true

class CreateTotallookDomain < ActiveRecord::Migration[8.0]
  def change
    create_table :accounts do |t|
      t.string   :name, null: false
      t.string   :slug, null: false, index: { unique: true }
      t.string   :a2a_key, null: false, index: { unique: true }
      t.string   :plan, default: "starter"
      t.jsonb    :brand_settings, default: {}
      t.timestamps
    end

    create_table :users do |t|
      t.string   :email, null: false, index: { unique: true }
      t.string   :password_digest
      t.references :account, foreign_key: true
      t.timestamps
    end

    create_table :consumers do |t|
      t.references :account, null: false, foreign_key: true
      t.string   :external_ref
      t.jsonb    :body_measurements, default: {}
      t.string   :fit_preference
      t.boolean  :adaptive_needs, default: false
      t.jsonb    :adaptive_details, default: {}
      t.timestamps
    end

    create_table :garments do |t|
      t.references :account, null: false, foreign_key: true
      t.string   :sku, null: false
      t.string   :name
      t.string   :category
      t.string   :primary_color_hex
      t.jsonb    :size_chart, default: {}
      t.string   :image_url
      t.boolean  :adaptive_friendly, default: false
      t.timestamps
      t.index [:account_id, :sku], unique: true
    end

    create_table :skin_profiles do |t|
      t.references :consumer, null: false, foreign_key: true
      t.string   :undertone
      t.string   :seasonal_palette
      t.jsonb    :raw_youcam_response, default: {}
      t.jsonb    :skin_concerns, default: []
      t.datetime :analyzed_at
      t.timestamps
    end

    create_table :vto_results do |t|
      t.references :consumer, null: false, foreign_key: true
      t.references :garment, null: false, foreign_key: true
      t.string   :try_on_image_url
      t.float    :fit_confidence
      t.jsonb    :raw_youcam_response, default: {}
      t.timestamps
    end

    create_table :total_look_recommendations do |t|
      t.references :account, null: false, foreign_key: true
      t.references :consumer, null: false, foreign_key: true
      t.references :garment, null: false, foreign_key: true
      t.references :skin_profile, foreign_key: true
      t.references :vto_result, foreign_key: true
      t.text     :rationale
      t.string   :status, default: "delivered"
      t.timestamps
    end
  end
end
