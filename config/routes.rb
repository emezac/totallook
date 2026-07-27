# frozen_string_literal: true

Rails.application.routes.draw do
  root to: "landing#index"
  get "up" => "rails/health#show", as: :rails_health_check

  get "hub", to: "dashboard#index", as: :hub
  get "demo/storefront", to: "storefront#index", as: :storefront_demo
  resources :dashboard, only: [:index]
  get "architecture", to: "architecture#index", as: :architecture
  get "traceability", to: "traceability#index", as: :traceability
  resources :stylist_reviews, only: [] do
    member do
      post :approve
      post :reject
    end
  end

  # Guided selfie capture: the browser posts a photo that already passed
  # face-quality checks, plus the attestation that says so.
  resources :skin_captures, only: %i[new create] do
    member { post :analyse }
  end

  # AgentKit console: HITL inbox, flow runs, factory dashboard.
  # A2A discovery is served at /.well-known/agent.json by the engine.
  mount Agentkit::Engine => "/agentkit"

  namespace :api do
    namespace :v1 do
      post "a2a/register",    to: "a2a#register"          # public: store onboarding
      post "a2a/agent_cards", to: "a2a#agent_card"
      post "a2a/garments",    to: "a2a#register_garment"  # store catalog upload
      post "a2a/tryon",       to: "a2a#tryon"             # face-less virtual try-on
      post "a2a/invoke",      to: "a2a#invoke"            # full total-look pipeline
      post "a2a/usage",       to: "a2a#usage"             # read-only quota snapshot
    end
  end
end
