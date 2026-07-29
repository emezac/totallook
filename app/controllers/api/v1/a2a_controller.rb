# frozen_string_literal: true

require "digest"

module Api
  module V1
    class A2AController < ActionController::API
      # `register` is the public entry point stores use to obtain their key,
      # so it is the only action that skips A2A authentication.
      before_action :authenticate_a2a_key!, except: [:register]
      # Meter the credit-consuming endpoints against the store's plan quota.
      before_action :enforce_quota!, only: %i[tryon invoke]

      # POST /api/v1/a2a/register
      # Self-service onboarding: a store creates its account and receives an
      # A2A key to use on every other endpoint. No prior credentials required.
      def register
        name = params[:name].to_s.strip
        return render json: { error: "name is required" }, status: :unprocessable_entity if name.blank?

        slug = (params[:slug].presence || name).parameterize
        if Account.exists?(slug: slug)
          return render json: { error: "slug '#{slug}' is already taken" }, status: :conflict
        end

        account = Account.create!(
          name: name,
          slug: slug,
          plan: params[:plan].presence || "starter",
          a2a_key: "key_#{slug.tr('-', '_')}_#{SecureRandom.hex(8)}"
        )
        account.users.create!(email: "owner@#{slug}.local", password: SecureRandom.hex(12))

        render json: {
          account:   { name: account.name, slug: account.slug, plan: account.plan },
          a2a_key:   account.a2a_key,
          usage:     "Send this key as the 'X-A2A-Key' header on all other A2A calls.",
          endpoints: a2a_endpoints
        }, status: :created
      rescue ActiveRecord::RecordInvalid => e
        render json: { error: e.message }, status: :unprocessable_entity
      end

      # POST /api/v1/a2a/agent_cards
      def agent_card
        render json: {
          protocol: "A2A",
          version: "1.0",
          account: { name: current_account.name, slug: current_account.slug },
          agents: [
            { id: "skin_diagnostic", name: "Skin Diagnostic Agent", input: ["selfie_url"], requires_face: true },
            { id: "styling_vto",     name: "Styling VTO Agent",     input: ["garment_sku|garment_image_url", "body_photo_url", "category (optional)"], requires_face: false },
            { id: "total_look",      name: "Total Look Coordinator", input: ["body_photo_url", "selfie_url (optional)", "collection (optional)"], requires_face: false }
          ],
          collections: current_account.garments.group(:category).count.map do |category, count|
            {
              id: category == "mens_tuxedo" ? "mens_tuxedos" : category,
              category: category,
              garments: count
            }
          end,
          vto_categories: YouCam.supported_categories,
          integration: integration_evidence,
          quota: QuotaGuard.usage(current_account),
          endpoints: a2a_endpoints
        }
      end

      # POST /api/v1/a2a/usage — read-only quota snapshot (not metered).
      def usage
        render json: QuotaGuard.usage(current_account)
      end

      # POST /api/v1/a2a/garments
      # Stores register (or update) a garment in their catalog so it can be
      # referenced by SKU in try-on and total-look requests.
      def register_garment
        sku = params[:sku].to_s.strip
        return render json: { error: "sku is required" }, status: :unprocessable_entity if sku.blank?

        garment = current_account.garments.find_or_initialize_by(sku: sku)
        garment.assign_attributes(
          name:              params[:name],
          category:          params[:category].presence || "apparel",
          primary_color_hex: params[:primary_color_hex],
          image_url:         params[:image_url],
          size_chart:        jsonify(params[:size_chart]) || garment.size_chart || {}
        )
        if params.key?(:adaptive_friendly)
          garment.adaptive_friendly = ActiveModel::Type::Boolean.new.cast(params[:adaptive_friendly])
        elsif garment.adaptive_friendly.nil?
          garment.adaptive_friendly = false
        end
        garment.save!

        render json: {
          status: "saved",
          garment: garment.as_json(only: %i[sku name category primary_color_hex image_url adaptive_friendly])
        }, status: :created
      rescue ActiveRecord::RecordInvalid => e
        render json: { error: e.message }, status: :unprocessable_entity
      end

      # POST /api/v1/a2a/tryon
      # Face-less virtual try-on: the store's main entry point. Needs only a
      # garment (by SKU or by public image URL) and a body photo. Browser demos
      # may upload the body photo directly; partner APIs can keep using a URL.
      def tryon
        body_photo = params[:body_photo].presence || params[:body_photo_url]
        if body_photo.blank?
          return render json: { error: "body_photo or body_photo_url is required" },
                        status: :unprocessable_entity
        end

        garment = resolve_garment_for_tryon
        return render json: { error: "provide garment_sku (from your catalog) or garment_image_url" }, status: :unprocessable_entity if garment.nil?

        consumer = find_or_create_consumer
        vto = StylingVTOAgent.new(user: a2a_agent_user, account: current_account)
                             .call(
                               consumer,
                               garment,
                               body_photo_url: body_photo,
                               category: params[:category],
                               gender: params[:gender]
                             )

        render json: {
          status:         "delivered",
          provider:       integration_evidence[:provider],
          integration:    integration_evidence,
          feature:        YouCam.vto_config(params[:category].presence || garment.category)[:feature],
          garment:        garment.as_json(only: %i[sku name category primary_color_hex image_url]),
          vto_category:   vto.raw_youcam_response["category"],
          vto_image_url:  durable_vto_url(vto),
          fit_confidence: vto.fit_confidence,
          confidence_notice: "TotalLook workflow heuristic; not a physical fit or size guarantee."
        }
      rescue YouCam::ApiError => e
        render json: { error: "Virtual try-on failed: #{e.message}" }, status: :unprocessable_entity
      end

      # POST /api/v1/a2a/invoke
      # Full Total Look pipeline. selfie_url is optional — without it (or if the
      # selfie fails facial analysis) the recommendation degrades to fashion-only.
      # Retailer camera clients may send a previously uploaded skin_capture_id;
      # it is always resolved inside the authenticated tenant.
      def invoke
        consumer = find_or_create_consumer
        capture = resolve_skin_capture(consumer)
        return if performed?

        recommendation = TotalLookCoordinatorAgent.new(
          user: a2a_agent_user,
          account: current_account
        ).call(
          consumer:       consumer,
          selfie_url:     params[:selfie_url],
          body_photo_url: params[:body_photo_url],
          skin_capture:   capture,
          garment_pool:   resolve_garment_pool
        )

        color_match = GarmentColorMatcher.new(recommendation.skin_profile)
                                         .evidence_for(recommendation.garment)
        render json: {
          status:        recommendation.status,
          garment:       recommendation.garment.as_json(only: %i[sku name primary_color_hex image_url]),
          vto_image_url: durable_vto_url(recommendation.vto_result),
          fit_confidence: recommendation.vto_result&.fit_confidence,
          rationale:     recommendation.rationale,
          skin_analyzed: recommendation.skin_profile.present?,
          integration: integration_evidence,
          confidence_notice: "TotalLook workflow heuristic; not a physical fit or size guarantee.",
          color_match: color_match,
          recommendation_id: recommendation.id
        }
      rescue TotalLookCoordinatorAgent::NoEligibleGarmentsError => e
        render json: { error: e.message }, status: :unprocessable_entity
      rescue YouCam::ApiError => e
        render json: { error: "Try-on failed: #{e.message}" }, status: :unprocessable_entity
      end

      private

      def integration_evidence
        real = ENV.fetch("YOUCAM_MODE", "fake") == "real"
        configured = !real || ENV["YOUCAM_API"].present? || ENV["YOUCAM_API_KEY"].present?
        {
          mode: real ? (configured ? "live" : "unconfigured") : "simulated",
          configured: configured,
          simulated: !real,
          provider: real ? "Perfect Corp YouCam API" : "TotalLook deterministic simulator",
          features: ["facial-color-tones", "skin-analysis", "cloth-v3"]
        }
      end

      # Partners cache and re-render what we hand them, so they must not get the
      # engine's pre-signed link — it dies two hours after the try-on. Serve our
      # own copy when we have it.
      def durable_vto_url(vto)
        return nil if vto.nil?
        return vto.try_on_image_url unless vto.image.attached?

        rails_blob_url(vto.image, host: request.base_url)
      end

      attr_reader :current_account

      def authenticate_a2a_key!
        key = request.headers["X-A2A-Key"]
        @current_account = Account.find_by(a2a_key: key)
        render json: { error: "Missing or invalid X-A2A-Key" }, status: :unauthorized unless @current_account
      end

      # Charge one unit against the store's plan quota. On success, expose the
      # remaining allowance via standard rate-limit headers; on exhaustion,
      # short-circuit with 429 + Retry-After.
      def enforce_quota!
        usage = QuotaGuard.charge!(current_account)
        set_quota_headers(usage)
      rescue QuotaGuard::QuotaExceeded => e
        response.headers["Retry-After"] = e.retry_after.to_s
        render json: {
          error:               "Quota exceeded",
          scope:               e.scope,
          limit:               e.limit,
          retry_after_seconds: e.retry_after,
          plan:                current_account.plan,
          upgrade_hint:        "Higher plans lift these limits (starter → pro → enterprise)."
        }, status: :too_many_requests
      end

      def set_quota_headers(usage)
        response.headers["X-RateLimit-Limit"]     = usage[:day][:limit].to_s
        response.headers["X-RateLimit-Remaining"] = usage[:day][:remaining].to_s
        response.headers["X-RateLimit-Scope"]     = "day"
      end

      # Resolve a garment for try-on: an existing catalog SKU, or an ad-hoc
      # garment created on the fly from a public image URL.
      def resolve_garment_for_tryon
        if params[:garment_sku].present?
          return current_account.garments.find_by(sku: params[:garment_sku])
        end

        url = params[:garment_image_url].to_s.strip
        return nil if url.blank?

        sku = "EXT-#{Digest::SHA1.hexdigest(url)[0, 12]}"
        current_account.garments.find_or_create_by!(sku: sku) do |g|
          g.name              = params[:garment_name].presence || "External garment"
          g.category          = params[:category].presence || "external"
          g.image_url         = url
          g.primary_color_hex = params[:primary_color_hex]
          g.adaptive_friendly = true
        end
      end

      def find_or_create_consumer
        ref = params[:consumer_ref].presence || "anon_#{SecureRandom.hex(4)}"
        current_account.consumers.find_or_create_by!(external_ref: ref)
      end

      def resolve_skin_capture(consumer)
        return nil if params[:skin_capture_id].blank?

        capture = current_account.skin_captures.find_by(id: params[:skin_capture_id])
        unless capture
          render json: { error: "skin_capture_id does not belong to this tenant" },
                 status: :unprocessable_entity
          return nil
        end

        if capture.consumer_id.present? && capture.consumer_id != consumer.id
          render json: { error: "skin_capture_id does not belong to this shopper session" },
                 status: :unprocessable_entity
          return nil
        end

        capture
      end

      def resolve_garment_pool
        case params[:collection].to_s
        when "mens_tuxedos"
          # Flow inputs cross a JSON persistence boundary. Materialise the
          # relation so Agentkit serialises each garment as a record reference
          # instead of treating ActiveRecord::Relation as a Hash-like object.
          current_account.garments.where(category: "mens_tuxedo").to_a
        else
          current_account.garments.to_a
        end
      end

      # A bot user that owns memories/logs created by A2A calls for this tenant.
      def a2a_agent_user
        current_account.users.first || current_account.users.create!(
          email: "bot@#{current_account.slug}.local",
          password: SecureRandom.hex(12)
        )
      end

      def a2a_endpoints
        {
          register:         "POST /api/v1/a2a/register",
          agent_cards:      "POST /api/v1/a2a/agent_cards",
          register_garment: "POST /api/v1/a2a/garments",
          tryon:            "POST /api/v1/a2a/tryon",
          total_look:       "POST /api/v1/a2a/invoke",
          usage:            "POST /api/v1/a2a/usage"
        }
      end

      # ActionController::Parameters → plain Hash for jsonb columns.
      def jsonify(value)
        return nil if value.nil?
        value.respond_to?(:to_unsafe_h) ? value.to_unsafe_h : value
      end
    end
  end
end
