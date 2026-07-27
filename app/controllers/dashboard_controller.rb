# frozen_string_literal: true

class DashboardController < ApplicationController
  def index
    @accounts = Account.order(:name)
    @current_account = (params[:account_id].present? ? Account.find_by(id: params[:account_id]) : nil) || Account.first

    return unless @current_account

    ActsAsTenant.with_tenant(@current_account) do
      @garments        = @current_account.garments.order(:sku).to_a
      @garments_count  = @garments.size
      @consumers_count = @current_account.consumers.count

      scope = TotalLookRecommendation.where(account_id: @current_account.id)
      @recommendations_count = scope.count
      @recommendations = scope.includes(:consumer, :garment, :skin_profile, :vto_result)
                              .order(created_at: :desc).limit(8).to_a

      @avg_fit_confidence = VTOResult.where(garment_id: @garments.map(&:id)).average(:fit_confidence)

      # HITL.pending returns value objects already ordered by priority, so the
      # old .order(created_at:) chain is gone.
      @pending_suggestions = Agentkit::SuggestionRecord.pending
                               .where("tenant_key = ? OR account_id = ?", "account:#{@current_account.id}", @current_account.id)
                               .order(created_at: :desc).to_a
      @brand_memories = Agentkit::MemoryRecord.where(account_id: @current_account.id)
                                               .order(created_at: :desc).limit(10).to_a
    end
  end
end
