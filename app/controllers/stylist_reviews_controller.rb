# frozen_string_literal: true

class StylistReviewsController < ApplicationController
  skip_before_action :verify_authenticity_token, raise: false

  def approve
    HITLStylistReviewService.approve(params[:id].to_i, user: current_reviewer)
    redirect_back fallback_location: root_path, notice: "Suggestion approved."
  end

  def reject
    HITLStylistReviewService.reject(
      params[:id].to_i,
      user: current_reviewer,
      code: params[:code].presence || :not_valuable,
      reason: params[:reason]
    )
    redirect_back fallback_location: root_path, notice: "Suggestion rejected."
  rescue Agentkit::UnknownRejectionCode => e
    redirect_back fallback_location: root_path, alert: e.message
  end

  private

  def current_reviewer
    respond_to?(:current_user) ? current_user : User.first
  end
end
