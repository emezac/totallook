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
end
