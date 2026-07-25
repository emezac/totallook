# frozen_string_literal: true

class CreateSkinCaptures < ActiveRecord::Migration[8.1]
  def change
    create_table :skin_captures do |t|
      t.references :account,  null: false, foreign_key: true
      t.references :consumer, null: true,  foreign_key: true

      # camera_kit | upload | url — how the image reached us, which is what
      # decides how much we trust it.
      t.string :source,    null: false, default: "url"
      t.string :status,    null: false, default: "unverified"
      t.string :image_url   # nil when the bytes arrive as an attachment

      # Verbatim result of the capture-time face checks, so a disagreement with
      # the analysis engine can be diagnosed rather than guessed at.
      t.jsonb  :attestation, null: false, default: {}

      t.string   :failure_reason        # face_too_small | face_angle | no_face | …
      t.string   :failure_strictness    # the face_angle_strictness_level in force
      t.bigint   :skin_profile_id
      t.datetime :analysed_at
      t.timestamps
    end

    add_index :skin_captures, %i[account_id created_at]
    add_index :skin_captures, %i[source status]
    add_index :skin_captures, :failure_reason
  end
end
