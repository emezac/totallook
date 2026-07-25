# frozen_string_literal: true

# What TotalLook can do, declared once. The A2A agent card at
# /.well-known/agent.json is generated from this — v0.1 hand-maintained a
# separate list inside the controller that drifted from reality.
#
# NOTE on loading: Zeitwerk only loads a file when the constant matching its
# path is referenced, so a file that merely runs `Capability.register` at the
# top level is never loaded (and fails eager-load in production). Registration
# therefore lives in a method called from a `to_prepare` hook, which also makes
# it reload cleanly in development.
module TotalLookCapabilities
  module_function

  def register_all
    Agentkit::Capability.register :total_look do |c|
      c.title       "Recomendación Total Look con prueba virtual"
      c.description "Analiza el color facial, filtra el catálogo de forma inclusiva y devuelve una prenda con try-on"
      c.flow        TotalLookFlow
      c.inputs      consumer_ref: :string, body_photo_url: :string, selfie_url: :string
      c.tags        :styling, :vto
      c.risk        :reversible
      c.hitl        :auto   # the flow escalates on its own when confidence is low
      c.cost        ->(_inputs) { 0.08 }
      c.preconditions { |_setup, ctx| ctx.account.present? && ctx.account.garments.exists? }
    end

    Agentkit::Capability.register :virtual_try_on do |c|
      c.title       "Prueba virtual sin rostro"
      c.description "Superpone una prenda sobre una foto de cuerpo entero; no requiere selfie"
      c.agent       StylingVTOAgent
      c.inputs      consumer_ref: :string, body_photo_url: :string, garment_sku: :string
      c.tags        :vto
      c.risk        :reversible
      c.hitl        :auto
      c.cost        ->(_inputs) { 0.03 }
      c.preconditions { |_setup, ctx| ctx.account.present? }
    end

    Agentkit::Capability.register :skin_diagnostic do |c|
      c.title       "Diagnóstico de color facial"
      c.description "Determina subtono y paleta estacional a partir de un selfie"
      c.agent       SkinDiagnosticAgent
      c.inputs      consumer_ref: :string, selfie_url: :string
      c.tags        :diagnostics
      c.risk        :reversible
      c.hitl        :auto
      c.cost        ->(_inputs) { 0.02 }
      c.preconditions { |_setup, ctx| ctx.account.present? }
    end
  end
end
