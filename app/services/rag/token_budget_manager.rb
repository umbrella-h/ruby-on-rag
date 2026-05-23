# frozen_string_literal: true

module Rag
  # Service for managing token budgets in RAG context
  # Helps ensure we don't exceed model context limits
  class TokenBudgetManager
    attr_reader :max_context, :memory_budget, :retrieval_budget,
                :output_budget, :system_prompt_budget

    # Initialize token budget manager
    #
    # @param max_context [Integer] Maximum context window size (default from ENV)
    # @param memory_budget [Integer] Tokens reserved for conversation history (default from ENV)
    # @param retrieval_budget [Integer] Tokens reserved for retrieved documents (default from ENV)
    # @param output_budget [Integer] Tokens reserved for model output (default from ENV)
    # @param system_prompt_budget [Integer] Tokens reserved for system prompt (default from ENV)
    def initialize(
      max_context: nil,
      memory_budget: nil,
      retrieval_budget: nil,
      output_budget: nil,
      system_prompt_budget: nil
    )
      @max_context = max_context || ENV.fetch("TOKEN_BUDGET_MAX_CONTEXT", 16000).to_i
      @memory_budget = memory_budget || ENV.fetch("TOKEN_BUDGET_MEMORY", 4000).to_i
      @retrieval_budget = retrieval_budget || ENV.fetch("TOKEN_BUDGET_RETRIEVAL", 8000).to_i
      @output_budget = output_budget || ENV.fetch("TOKEN_BUDGET_OUTPUT", 2000).to_i
      @system_prompt_budget = system_prompt_budget || ENV.fetch("TOKEN_BUDGET_SYSTEM_PROMPT", 500).to_i
    end

    # Calculate available tokens for retrieval given current usage
    #
    # @param used_tokens [Hash] Hash with :memory, :system_prompt usage
    # @return [Integer] Available tokens for retrieval
    def available_for_retrieval(used_tokens = {})
      used = used_tokens.values.sum
      remaining = max_context - output_budget - used
      [ remaining, retrieval_budget ].min
    end

    # Calculate available tokens for conversation memory
    #
    # @return [Integer] Maximum tokens for conversation history
    def available_for_memory
      memory_budget
    end

    # Check if we're within budget
    #
    # @param used_tokens [Hash] Token usage breakdown
    # @return [Boolean] True if within budget
    def within_budget?(used_tokens = {})
      total_used = used_tokens.values.sum
      total_used + output_budget <= max_context
    end

    # Get budget summary
    #
    # @return [Hash] Budget allocation summary
    def summary
      {
        max_context: max_context,
        allocations: {
          memory: memory_budget,
          retrieval: retrieval_budget,
          output: output_budget,
          system_prompt: system_prompt_budget
        },
        total_allocated: memory_budget + retrieval_budget + output_budget + system_prompt_budget,
        buffer: max_context - (memory_budget + retrieval_budget + output_budget + system_prompt_budget)
      }
    end
  end
end
