# frozen_string_literal: true

module Agentkit
  class ApplicationAgent
    attr_reader :current_user, :current_account

    def initialize(user: nil, account: nil)
      @current_user    = user
      @current_account = account || user&.account
    end

    def call(*args, **kwargs)
      raise NotImplementedError, "#{self.class.name}#call must be implemented"
    end

    # ─── LLM Helper ─────────────────────────────────────────────────────────

    # Standard chat completion helper for agents.
    # Automatically resolves model profile, injects system prompt / context,
    # logs token usage, cost, and duration to AgentLog.
    #
    # @param prompt  [String]          User prompt text.
    # @param model   [Symbol, String]  Profile symbol or explicit model string.
    #                                  Nil → uses default model.
    # @param system  [String, nil]     System prompt override.
    def chat(prompt, model: nil, system: nil)
      model_str = Agentkit::ModelRouter.resolve(model)
      system_prompt = system || build_context

      started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)

      chat_session = RubyLLM.chat(model: model_str)
      chat_session.with_instructions(system_prompt) if system_prompt.present?
      response = chat_session.ask(prompt)

      duration_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at) * 1000).round

      agent_log(
        event:   "completed",
        payload: {
          model:        model_str,
          tokens:       response.try(:usage)&.try(:total_tokens),
          duration_ms:  duration_ms,
          prompt_preview: prompt.to_s.first(500)
        }
      )

      response.content
    rescue StandardError => e
      agent_log(event: "failed", payload: { error: e.message, model: model_str })
      raise
    end

    # ─── Memory ───────────────────────────────────────────────────────────────

    # Store a memory and schedule async embedding.
    def remember!(content, memory_type: :observation, tags: [], confidence: 0.7, source_agent: self.class.name, type: nil)
      m_type = (type || memory_type).to_s
      mem = Memory.create!(
        user:         current_user,
        account:      current_account,
        content:      content,
        memory_type:  m_type,
        tags:         Array(tags),
        confidence:   confidence,
        source_agent: source_agent.to_s,
        status:       "raw"
      )
      EmbeddingJob.perform_later(mem.id)
      mem
    end
    alias_method :memorize!, :remember!

    # Vector search memories across user/account.
    def recall!(query_text, k: 5, types: nil, min_confidence: 0.0)
      scope = Memory.for_account(current_account).high_confidence(min_confidence)
      scope = scope.by_type(*types) if types.present?
      scope.limit(k)
    end

    # ─── HITL Escalation ──────────────────────────────────────────────────────

    # Creates a suggestion for human approval when confidence is below threshold.
    def escalate_to_human!(title:, description: nil, payload: {}, priority: :medium, suggestable: nil, type: "hitl_approval")
      AgentSuggestion.create!(
        user:            current_user,
        suggestion_type: type.to_s,
        title:           title,
        description:     description,
        payload:         payload,
        priority:        priority.to_s,
        source_agent:    self.class.name,
        suggestable:     suggestable,
        status:          "pending"
      )
    end
    alias_method :suggest!, :escalate_to_human!

    # ─── Context Builder ──────────────────────────────────────────────────────

    # Builds base context combining domain context, memories, and instructions.
    def build_context(query: nil)
      parts = []
      parts << domain_context if respond_to?(:domain_context)

      if query.present?
        memories = recall!(query, k: 3)
        if memories.any?
          mem_text = memories.map { |m| "• #{m.content}" }.join("\n")
          parts << "Memorias relevantes:\n#{mem_text}"
        end
      end

      parts.join("\n\n")
    end

    private

    def agent_log(event:, payload: {})
      AgentLog.create!(
        agent_name:  self.class.name,
        user:        current_user,
        event_type:  event,
        status:      event,
        duration_ms: payload[:duration_ms],
        tokens_used: payload[:tokens],
        payload:     payload
      )
    rescue StandardError => e
      Rails.logger.error("[AgentKit] Failed to write agent log: #{e.message}")
    end
  end
end
