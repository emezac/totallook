# frozen_string_literal: true

class ArchitectureController < ApplicationController
  def index
    @youcam_mode = ENV.fetch("YOUCAM_MODE", "fake")
    @accounts_count = Account.count
    @garments_count = Garment.count
    @memories_count = Agentkit::Memory.count
    @agents_count = 4
  end
end
