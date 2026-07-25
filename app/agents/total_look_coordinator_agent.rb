# frozen_string_literal: true

# Public entry point for the Total Look pipeline, unchanged for callers: the
# A2A controller and the request specs still do
# `TotalLookCoordinatorAgent.new(user:, account:).call(consumer:, ...)`.
#
# The orchestration itself moved to TotalLookFlow, which gives it a persisted
# run, a step timeline, per-step cost and duration, and resumability — none of
# which the imperative version had.
class TotalLookCoordinatorAgent < ApplicationAgent
  # Kept at this constant so existing rescues keep matching.
  NoEligibleGarmentsError = TotalLookFlow::NoEligibleGarmentsError

  def call(consumer:, body_photo_url:, selfie_url: nil, garment_pool: nil, skin_capture: nil)
    result = TotalLookFlow.call(
      context:        agent_context,
      consumer:       consumer,
      body_photo_url: body_photo_url,
      selfie_url:     selfie_url,
      garment_pool:   garment_pool,
      skin_capture:   skin_capture
    )

    raise_domain_error(result) if result.err?

    # `escalate` is conditional, so the recommendation comes from whichever of
    # the two steps last touched it.
    run = result.run
    (run.step(:escalate)&.result if run.step(:escalate)&.completed?) || run.step(:persist).result
  end

  private

  # A flow failure wraps the original exception; re-raise the domain one so
  # callers keep their existing rescue clauses.
  def raise_domain_error(result)
    cause = result.error.respond_to?(:cause_error) ? result.error.cause_error : nil
    raise cause if cause.is_a?(NoEligibleGarmentsError)
    raise cause || result.error
  end
end
