# frozen_string_literal: true

require "rails_helper"

# These pages broke on the v0.2 migration and nobody found out until someone
# opened them: /architecture called Agentkit::Memory.count, which did not
# exist, and /traceability referenced three v0.1 constants that were renamed.
#
# Asserted against the rendered body rather than instance variables — what the
# operator reads is the thing that has to be true, and these pages have already
# shipped numbers that were not.
RSpec.describe "Operator pages", type: :request do
  let!(:account) do
    Account.create!(name: "Aurora Atelier", slug: "aurora-#{SecureRandom.hex(3)}", a2a_key: "k#{SecureRandom.hex(4)}")
  end

  # Tags stripped so assertions are about the text, not the markup.
  def text
    response.body.gsub(/<[^>]+>/, " ").gsub(/\s+/, " ")
  end

  describe "GET /architecture" do
    before { get "/architecture" }

    it "renders" do
      expect(response).to have_http_status(:ok)
    end

    # Was hardcoded to 4 while five agents existed.
    it "counts the agents that actually exist" do
      expect(ApplicationAgent.descendants.size).to be_positive
      expect(text).to match(/#{ApplicationAgent.descendants.size}\s+Agents/i)
    end

    # The page claimed 1536 while the engine rejects anything outside
    # [512, 768, 1024] — so every vector write failed.
    it "reports a dimension the engine will actually accept" do
      expect([512, 768, 1024]).to include(Agentkit.config.memory.embedding.dimensions)
      expect(text).to include("#{Agentkit.config.memory.embedding.dimensions}-dimension")
      expect(text).not_to include("1536")
    end

    # It said ivfflat; the index is HNSW.
    it "names the index the database actually has" do
      index = ActiveRecord::Base.connection.indexes("agentkit_memories")
                                .find { |i| i.name == "idx_agentkit_memories_embedding" }
      expect(index.using.to_s).to eq("hnsw")
      expect(text).to match(/hnsw/i)
      expect(text).not_to match(/ivfflat/i)
    end

    # On-demand vectorisation is the point of the memory layer, so the page
    # must not present every stored memory as though it carried a vector.
    it "says how many memories are vectorised rather than implying all are" do
      expect(text).to match(/memories · \d+ vectorised/)
    end
  end

  describe "GET /traceability" do
    it "renders" do
      get "/traceability"
      expect(response).to have_http_status(:ok)
    end

    it "reads the v2 audit trail rather than v0.1's AgentLog" do
      Agentkit::Audit.record(
        event_type: "llm.call", agent_name: "RationaleAgent", status: "completed",
        usage: Agentkit::Usage.new(input_tokens: 120, output_tokens: 45,
                                   cost_usd: 0.0002, model: "qwen-flash")
      )

      get "/traceability"
      expect(text).to include("RationaleAgent")
    end

    # v2 splits what v0.1 stored as one figure, because input and output are
    # priced differently. The page shows the total.
    it "adds input and output tokens back together" do
      Agentkit::Audit.record(
        event_type: "llm.call", agent_name: "A", status: "completed",
        usage: Agentkit::Usage.new(input_tokens: 100, output_tokens: 25)
      )

      expect(Agentkit::AuditRecord.total_tokens).to eq(125)
      get "/traceability"
      expect(response).to have_http_status(:ok)
    end

    # The model's own scope treats "error" as failed too; a bare
    # where(status: "failed") would have missed it.
    it "counts an errored invocation as failed" do
      Agentkit::Audit.record(event_type: "llm.call", agent_name: "A", status: "error")

      expect(Agentkit::AuditRecord.failed.count).to be_positive
      get "/traceability"
      expect(response).to have_http_status(:ok)
    end
  end
end

# All-time stats only ever get less informative. This app carries ten failures
# from a configuration that no longer exists — Gemini and Anthropic keys, from
# before the v2 migration — and an unbounded count folds them into "how is it
# going" forever. The window does not hide a recent failure; it stops a fixed
# one being reported as current for good.
RSpec.describe "Traceability stats window", type: :request do
  def audit(status:, at:)
    Agentkit::Audit.record(event_type: "llm.call", agent_name: "A", status: status)
    Agentkit::AuditRecord.order(:id).last.update_columns(occurred_at: at)
  end

  before do
    audit(status: "failed",    at: 40.days.ago)   # the config we already fixed
    audit(status: "failed",    at: 40.days.ago)
    audit(status: "completed", at: 1.hour.ago)    # how it is actually going
  end

  def stats_for(period)
    get "/traceability", params: { period: period }
    controller.view_assigns["stats"]
  end

  it "defaults to a recent window rather than all of history" do
    get "/traceability"
    expect(controller.view_assigns["period"]).to eq(TraceabilityController::DEFAULT_PERIOD)
  end

  it "excludes failures from a configuration that no longer exists" do
    stats = stats_for("24h")
    expect(stats[:failed]).to eq(0)
    expect(stats[:successful]).to eq(1)
  end

  it "still shows everything when asked for it" do
    stats = stats_for("all")
    expect(stats[:failed]).to eq(2)
    expect(stats[:total_invocations]).to eq(3)
  end

  it "ignores a period it does not recognise" do
    get "/traceability", params: { period: "since-forever" }
    expect(controller.view_assigns["period"]).to eq(TraceabilityController::DEFAULT_PERIOD)
    expect(response).to have_http_status(:ok)
  end

  # Memories and pending reviews are states, not events — windowing them would
  # be meaningless.
  it "leaves state counts absolute" do
    expect(stats_for("24h")[:memories_stored]).to eq(stats_for("all")[:memories_stored])
  end
end
