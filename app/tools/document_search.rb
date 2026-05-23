# frozen_string_literal: true

# RAG tool that searches the knowledge base for relevant information
# The LLM will automatically call this tool when it needs information from the knowledge base
class DocumentSearch < RubyLLM::Tool
  # Dynamic description based on knowledge base domain
  domain = ENV.fetch("KNOWLEDGE_BASE_DOMAIN", "specific topics and documentation")
  description "Searches the knowledge base for information about #{domain}. Use this tool when the user's question requires specific facts or details from the knowledge base."

  param :query, type: :string, desc: "The search query to find relevant documents in the knowledge base (keep it concise, under 200 characters)"
  param :top_k, type: :integer, desc: "Number of results to return (1-50, default from ENV)", required: false
  param :use_mmr, type: :boolean, desc: "Use Maximal Marginal Relevance for diverse results (reduces redundancy)", required: false

  def execute(query:, top_k: nil, use_mmr: nil)
    # Initialize retriever with parameters from ENV or arguments
    # Ensure numeric parameters are integers (LLM may pass strings)
    retriever = Rag::VectorRetriever.new(
      top_k: top_k&.to_i || ENV.fetch("TOP_K_RESULTS", 5).to_i,
      similarity_threshold: ENV.fetch("SIMILARITY_THRESHOLD", 0.7).to_f,
      use_mmr: use_mmr.nil? ? (ENV.fetch("USE_MMR", "false") == "true") : use_mmr
    )

    # Retrieve relevant chunks
    chunks = retriever.retrieve(query, DocumentChunk)

    # Store chunks in thread-local variable for source extraction
    Thread.current[:last_search_chunks] = chunks

    # Return empty message if no results found
    return "No relevant documents found." if chunks.empty?

    # Format context for LLM
    Rag::ContextFormatter.format_for_llm(chunks)
  end
end
