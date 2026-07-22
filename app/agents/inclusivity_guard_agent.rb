# frozen_string_literal: true

class InclusivityGuardAgent
  def self.filter(garments, consumer)
    scope = garments

    if consumer.adaptive_needs
      scope = scope.where(adaptive_friendly: true)
    end

    # Never rely on nominal sizes — filter by body measurements
    scope.select { |g| fits_measurements?(g, consumer) }
  end

  def self.fits_measurements?(garment, consumer)
    chart = garment.size_chart
    m     = consumer.body_measurements
    return true if chart.blank? || m.blank?

    chart.values.any? do |range|
      m["bust"].to_f.between?(range["bust_min"].to_f, range["bust_max"].to_f)
    end
  end
end
