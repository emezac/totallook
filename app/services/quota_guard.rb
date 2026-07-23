# frozen_string_literal: true

# Per-store API quota enforcement. Meters the credit-consuming A2A endpoints
# (tryon, invoke) against per-plan daily and per-minute limits.
#
#   QuotaGuard.charge!(account)  # increments counters, raises if over limit
#   QuotaGuard.usage(account)    # read-only snapshot (no increment)
class QuotaGuard
  class QuotaExceeded < StandardError
    attr_reader :scope, :limit, :retry_after

    def initialize(scope:, limit:, retry_after:)
      @scope = scope
      @limit = limit
      @retry_after = retry_after
      super("Quota exceeded for the #{scope} window (limit #{limit}).")
    end
  end

  # Overridable via ENV for demos, e.g. QUOTA_STARTER_DAY=5.
  PLAN_LIMITS = {
    "starter"    => { day: 100,    minute: 20 },
    "pro"        => { day: 1_000,  minute: 60 },
    "enterprise" => { day: 10_000, minute: 120 }
  }.freeze
  DEFAULT_PLAN = "starter"

  def self.limits_for(account)
    base = PLAN_LIMITS[account.plan] || PLAN_LIMITS[DEFAULT_PLAN]
    plan = (account.plan.presence || DEFAULT_PLAN).upcase
    {
      day:    ENV.fetch("QUOTA_#{plan}_DAY",    base[:day]).to_i,
      minute: ENV.fetch("QUOTA_#{plan}_MINUTE", base[:minute]).to_i
    }
  end

  # Increments the day + minute counters, then raises QuotaExceeded if either
  # window is now over its limit. Returns a usage snapshot on success.
  def self.charge!(account)
    limits = limits_for(account)
    now    = Time.current.utc

    day_used = ApiUsageCounter.bump!(account.id, "day",    now.strftime("%Y-%m-%d"))
    min_used = ApiUsageCounter.bump!(account.id, "minute", now.strftime("%Y-%m-%dT%H:%M"))

    if min_used > limits[:minute]
      raise QuotaExceeded.new(scope: "minute", limit: limits[:minute], retry_after: 60 - now.sec)
    end
    if day_used > limits[:day]
      raise QuotaExceeded.new(scope: "day", limit: limits[:day], retry_after: (now.end_of_day - now).to_i + 1)
    end

    snapshot(account, limits, day_used, min_used)
  end

  # Read-only usage snapshot for the current windows (no increment).
  def self.usage(account)
    limits = limits_for(account)
    now    = Time.current.utc
    day_used = ApiUsageCounter.current(account.id, "day",    now.strftime("%Y-%m-%d"))
    min_used = ApiUsageCounter.current(account.id, "minute", now.strftime("%Y-%m-%dT%H:%M"))
    snapshot(account, limits, day_used, min_used)
  end

  def self.snapshot(account, limits, day_used, min_used)
    {
      plan:   account.plan,
      day:    { used: day_used, limit: limits[:day],    remaining: [limits[:day] - day_used, 0].max },
      minute: { used: min_used, limit: limits[:minute], remaining: [limits[:minute] - min_used, 0].max }
    }
  end
end
