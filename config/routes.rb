# frozen_string_literal: true

Rails.application.routes.draw do
  root to: "dashboard#index"
  get "up" => "rails/health#show", as: :rails_health_check

  resources :dashboard, only: [:index]
  get "architecture", to: "architecture#index", as: :architecture
  get "traceability", to: "traceability#index", as: :traceability
  resources :stylist_reviews, only: [] do
    member do
      post :approve
      post :reject
    end
  end

  namespace :api do
    namespace :v1 do
      post "a2a/agent_cards", to: "a2a#agent_card"
      post "a2a/invoke",      to: "a2a#invoke"
    end
  end
end
