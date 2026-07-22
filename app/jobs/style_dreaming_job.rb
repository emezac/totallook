# frozen_string_literal: true

class StyleDreamingJob < ApplicationJob
  queue_as :default

  def perform
    Account.find_each do |account|
      consolidate_for(account)
    end
  end

  def consolidate_for(account)
    ActsAsTenant.with_tenant(account) do
      # 1. Retrieve recent consumer memories
      recent_memories = Agentkit::Memory.where(account_id: account.id)
                                         .where("created_at > ?", 7.days.ago)
                                         .limit(100)

      return if recent_memories.empty?

      # 2. Synthesize trends via LLM
      text = recent_memories.map(&:content).join("\n")
      agent_user = account.users.first || User.create!(
        email: "dreamer@#{account.slug}.local",
        password: "dreamer-pass-s3cure!",
        account: account
      )

      agent = ApplicationAgent.new(user: agent_user, account: account)
      synthesis = agent.chat(
        "Analyse these observations from recent recommendations and identify 2 general " \
        "style patterns or trends for the brand #{account.name}:\n#{text}",
        model: :fast
      )

      # 3. Memorize high-level brand pattern
      agent.memorize!(
        synthesis.to_s,
        tags: ["brand_pattern", "dreaming", account.slug],
        type: "pattern",
        confidence: 0.90
      )
    end
  end
end
