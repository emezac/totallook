# frozen_string_literal: true

class StylistReviewsController < ApplicationController
  skip_before_action :verify_authenticity_token, raise: false

  def approve
    suggestion = Agentkit::AgentSuggestion.find(params[:id])
    user = suggestion.user || User.first
    HITLStylistReviewService.approve(suggestion.id, user: user)
    redirect_back fallback_location: root_path, notice: "Suggestion approved."
  end

  def reject
    suggestion = Agentkit::AgentSuggestion.find(params[:id])
    user = suggestion.user || User.first
    HITLStylistReviewService.reject(suggestion.id, user: user, reason: params[:reason] || "Rejected by stylist")
    redirect_back fallback_location: root_path, notice: "Suggestion rejected."
  end
end
