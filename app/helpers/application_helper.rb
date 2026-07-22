# frozen_string_literal: true

module ApplicationHelper
  # Representative colour for a skin undertone, so colour analysis can be
  # shown as a visual swatch instead of plain text.
  UNDERTONE_HEX = {
    "warm"    => "#e3a86b",
    "cool"    => "#b9a7c4",
    "neutral" => "#d3c3ac",
    "olive"   => "#a9a06a"
  }.freeze

  # Seasonal palettes - mid tone for each season. Spanish keys are kept so
  # records created before the app moved to English still resolve.
  PALETTE_HEX = {
    "spring" => "#f2b263", "primavera" => "#f2b263",
    "summer" => "#a8bcd4", "verano"    => "#a8bcd4",
    "autumn" => "#b06a3b", "otoño"     => "#b06a3b",
    "winter" => "#3f4a6b", "invierno"  => "#3f4a6b"
  }.freeze

  def undertone_hex(undertone)
    UNDERTONE_HEX.fetch(undertone.to_s.downcase.strip, "#c9c4bb")
  end

  def palette_hex(palette)
    key = palette.to_s.downcase
    PALETTE_HEX.find { |name, _| key.include?(name) }&.last || "#c9c4bb"
  end

  def status_badge_class(status)
    case status.to_s
    when "delivered", "completed", "approved" then "badge-green"
    when "pending_hitl", "pending", "medium"  then "badge-yellow"
    when "rejected", "failed", "high"         then "badge-red"
    when "delivered_overridden"               then "badge-purple"
    else "badge-muted"
    end
  end

  def status_label(status)
    {
      "delivered"            => "Delivered",
      "pending_hitl"         => "In review",
      "delivered_overridden" => "Overridden",
      "rejected"             => "Rejected"
    }.fetch(status.to_s, status.to_s.tr("_", " "))
  end

  # Editorial index: 01, 02, 03...
  def idx(number)
    format("%02d", number)
  end
end
