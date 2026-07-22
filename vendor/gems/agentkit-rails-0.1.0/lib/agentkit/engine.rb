# frozen_string_literal: true

require "rails/engine"

module Agentkit
  class Engine < ::Rails::Engine
    isolate_namespace Agentkit

    # ─── Eager load paths ────────────────────────────────────────────────────
    config.eager_load_paths += %W[
      #{root}/lib
      #{root}/app/agents
      #{root}/app/jobs
      #{root}/app/models
      #{root}/app/concerns
      #{root}/app/controllers
    ]

    # ─── Migrations ───────────────────────────────────────────────────────────
    initializer "agentkit.migrations" do |app|
      unless app.root.to_s == root.to_s
        config.paths["db/migrate"].expanded.each do |path|
          app.config.paths["db/migrate"] << path
        end
      end
    end

    # ─── Routes ───────────────────────────────────────────────────────────────
    initializer "agentkit.routes" do
      config.after_initialize do
        # Routes initialization if needed
      end
    end
  end
end
