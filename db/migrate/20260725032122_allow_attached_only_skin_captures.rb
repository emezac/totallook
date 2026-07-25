# frozen_string_literal: true

# A Camera Kit capture arrives as bytes, not as a URL: the image lives in an
# ActiveStorage attachment and there is nothing to put in image_url.
class AllowAttachedOnlySkinCaptures < ActiveRecord::Migration[8.1]
  def change
    change_column_null :skin_captures, :image_url, true
  end
end
