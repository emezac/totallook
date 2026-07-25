# frozen_string_literal: true

class ApplicationAgent < Agentkit::Agent
  alias_method :user, :current_user
  alias_method :account, :current_account

  def domain_context
    return "" unless current_account

    "Brand: #{current_account.name}. Plan: #{current_account.plan}. " \
      "Catalog: #{current_account.garments.count} active garments."
  end

  def you_cam
    YouCam.client
  end

  # The `memorize!` override that gated on AGENTKIT_MEMORY is gone. Storing and
  # vectorising are separate decisions now: `memory.level = :hybrid` keeps every
  # observation (and the audit trail we used to lose), while
  # `embedding.policy = :on_promotion` means only promoted insights cost a
  # DashScope embedding. Per-agent tuning is declarative — see the agents below.
  alias_method :remember!, :memorize!
end
