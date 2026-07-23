# frozen_string_literal: true

class ApplicationAgent < Agentkit::ApplicationAgent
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

  # Memory is opt-in (AGENTKIT_MEMORY=on → :rag feature). While disabled,
  # memorize! is a no-op: no Agentkit::Memory rows and, crucially, no
  # EmbeddingJob / DashScope embedding calls per skin diagnosis or try-on.
  def memorize!(*args, **kwargs)
    return nil unless Agentkit.config.feature?(:rag)

    super
  end
  alias_method :remember!, :memorize!
end
