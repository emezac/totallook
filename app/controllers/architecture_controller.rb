# frozen_string_literal: true

# The numbers on this page are its claim to being a reference. A hardcoded
# count that drifts is worse than no count, so anything derivable is derived.
class ArchitectureController < ApplicationController
  def index
    @youcam_mode    = ENV.fetch("YOUCAM_MODE", "fake")
    @accounts_count = Account.count
    @garments_count = Garment.count
    @memories_count = Agentkit::Memory.count
    # Under `embedding.policy = :on_promotion` most memories deliberately carry
    # no vector. Printing the total beneath a "1536d" label implied they all
    # did — and none of them did.
    @embedded_count = Agentkit::MemoryRecord.where(embedding_status: "embedded").count
    @embedding_dims = Agentkit.config.memory.embedding.dimensions
    @agents_count   = agent_count
  end

  private

  # Was hardcoded to 4 while six agents existed. Eager load first, or
  # `descendants` only sees whichever agents this request happened to touch.
  def agent_count
    Rails.application.eager_load! unless Rails.application.config.eager_load
    ApplicationAgent.descendants.size
  end
end
