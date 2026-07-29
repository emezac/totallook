# frozen_string_literal: true

class InclusivityGuardAgent
  def self.filter(garments, consumer)
    scope = garments

    if consumer.adaptive_needs
      # Flow inputs are materialised before crossing Agentkit's persistence
      # boundary, so this method can receive either an ActiveRecord relation or
      # an Array of garments. Enumerable filtering preserves the same policy
      # for both without assuming a database-backed scope.
      scope = scope.select(&:adaptive_friendly?)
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
