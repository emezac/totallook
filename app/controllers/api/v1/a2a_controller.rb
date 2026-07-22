# frozen_string_literal: true

module Api
  module V1
    class A2AController < ActionController::API
      before_action :authenticate_a2a_key!

      # POST /api/v1/a2a/agent_cards
      def agent_card
        render json: {
          protocol: "A2A",
          version: "1.0",
          account: { name: current_account.name, slug: current_account.slug },
          agents: [
            { id: "skin_diagnostic", name: "Skin Diagnostic Agent", input: ["selfie_url"] },
            { id: "styling_vto",     name: "Styling VTO Agent",     input: ["garment_sku", "body_photo_url"] },
            { id: "total_look",      name: "Total Look Coordinator", input: ["selfie_url", "body_photo_url"] }
          ]
        }
      end

      # POST /api/v1/a2a/invoke
      def invoke
        consumer = current_account.consumers.find_or_create_by!(external_ref: params[:consumer_ref].presence || "anon_#{SecureRandom.hex(4)}")

        agent_user = current_account.users.first || User.create!(
          email: "bot@#{current_account.slug}.local",
          password: "a2a-secret-pass!",
          account: current_account
        )

        recommendation = TotalLookCoordinatorAgent.new(
          user: agent_user,
          account: current_account
        ).call(
          consumer:       consumer,
          selfie_url:     params[:selfie_url],
          body_photo_url: params[:body_photo_url]
        )

        render json: {
          status:        recommendation.status,
          garment:       recommendation.garment.as_json(only: %i[sku name primary_color_hex image_url price]),
          vto_image_url: recommendation.vto_result&.try_on_image_url,
          rationale:     recommendation.rationale
        }
      rescue TotalLookCoordinatorAgent::NoEligibleGarmentsError => e
        render json: { error: e.message }, status: :unprocessable_entity
      end

      private

      attr_reader :current_account

      def authenticate_a2a_key!
        key = request.headers["X-A2A-Key"]
        @current_account = Account.find_by(a2a_key: key)
        render json: { error: "Missing or invalid X-A2A-Key" }, status: :unauthorized unless @current_account
      end
    end
  end
end
