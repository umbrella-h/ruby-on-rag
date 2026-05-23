# frozen_string_literal: true

require "matrix"

module Rag
  # Retrieve relevant document chunks using vector similarity
  class VectorRetriever
    attr_reader :top_k, :similarity_threshold, :use_mmr, :mmr_lambda, :mmr_fetch_k, :embedding_model

    # Initialize vector retriever
    #
    # @param top_k [Integer] Number of results to return (default from ENV or 5)
    # @param similarity_threshold [Float] Minimum similarity score (default from ENV or 0.7)
    # @param use_mmr [Boolean] Whether to use MMR algorithm (default from ENV or false)
    # @param mmr_lambda [Float] MMR trade-off parameter 0-1 (default from ENV or 0.5)
    # @param mmr_fetch_k [Integer] Number of candidates to fetch for MMR (default from ENV or 20)
    # @param embedding_model [String] OpenAI embedding model to use (default from ENV)
    def initialize(
      top_k: nil,
      similarity_threshold: nil,
      use_mmr: nil,
      mmr_lambda: nil,
      mmr_fetch_k: nil,
      embedding_model: nil
    )
      @top_k = (top_k || ENV.fetch("TOP_K_RESULTS", 5)).to_i
      @similarity_threshold = (similarity_threshold || ENV.fetch("SIMILARITY_THRESHOLD", 0.7)).to_f
      @use_mmr = use_mmr.nil? ? ENV.fetch("USE_MMR", "false") == "true" : use_mmr
      @mmr_lambda = (mmr_lambda || ENV.fetch("MMR_LAMBDA", 0.5)).to_f
      @mmr_fetch_k = (mmr_fetch_k || ENV.fetch("MMR_FETCH_K", 20)).to_i
      @embedding_model = embedding_model || ENV.fetch("OPENAI_EMBEDDING_MODEL", "text-embedding-3-small")
    end

    # Retrieve most relevant chunks for a query
    #
    # @param query [String] Search query
    # @param document_model [Class] ActiveRecord model class for documents (e.g., Document)
    # @return [Array<Hash>] List of chunk dictionaries with similarity scores
    def retrieve(query, document_model)
      # Generate query embedding using RubyLLM with specified model
      query_embedding = RubyLLM.embed(query, model: embedding_model).vectors

      if use_mmr
        retrieve_with_mmr(query_embedding, document_model)
      else
        retrieve_direct(query_embedding, document_model)
      end
    end

    private

    # Direct vector similarity retrieval without MMR
    #
    # @param query_embedding [Array<Float>] Query vector embedding
    # @param document_model [Class] ActiveRecord model class
    # @return [Array<Hash>] List of chunk dictionaries
    def retrieve_direct(query_embedding, document_model)
      # Search similar chunks using Neighbor gem
      chunks = document_model
        .nearest_neighbors(:embedding, query_embedding, distance: "cosine")
        .limit(top_k)

      # Convert to hash format and filter by similarity threshold
      results = []
      chunks.each do |chunk|
        # Calculate similarity score (1 - cosine distance)
        score = calculate_similarity_score(query_embedding, chunk.embedding)

        next if score < similarity_threshold

        results << {
          chunk_id: chunk.id,
          document_id: chunk.document_id,
          content: chunk.content,
          source_file: chunk.source_filename,
          heading_path: chunk.heading_path,
          chunk_index: chunk.chunk_index,
          similarity_score: score,
          chunk_metadata: chunk.chunk_metadata
        }
      end

      results
    end

    # Retrieve chunks using Maximal Marginal Relevance (MMR) algorithm
    #
    # MMR balances relevance to query with diversity among results.
    #
    # Process:
    # 1. Fetch top_n candidates (e.g., 20) using vector similarity
    # 2. Select top_k results (e.g., 5) using MMR:
    #    - First: Select chunk most similar to query
    #    - Then iteratively:
    #      a. For each remaining candidate:
    #         - Calculate similarity to query
    #         - Calculate max similarity to already selected chunks
    #         - Apply MMR formula: λ * sim(query) - (1-λ) * max_sim(selected)
    #      b. Select candidate with highest MMR score
    #
    # @param query_embedding [Array<Float>] Query vector embedding
    # @param document_model [Class] ActiveRecord model class
    # @return [Array<Hash>] List of chunk dictionaries selected by MMR
    def retrieve_with_mmr(query_embedding, document_model)
      # Step 1: Fetch more candidates than we need
      candidates_raw = document_model
        .nearest_neighbors(:embedding, query_embedding, distance: "cosine")
        .limit(mmr_fetch_k)

      return [] if candidates_raw.empty?

      # Convert to list with embeddings and scores
      candidates = []
      query_similarities = []
      embeddings = []

      candidates_raw.each do |chunk|
        next if chunk.embedding.nil?

        score = calculate_similarity_score(query_embedding, chunk.embedding)
        next if score < similarity_threshold

        candidates << {
          chunk_id: chunk.id,
          document_id: chunk.document_id,
          content: chunk.content,
          source_file: chunk.source_filename,
          heading_path: chunk.heading_path,
          chunk_index: chunk.chunk_index,
          similarity_score: score,
          chunk_metadata: chunk.chunk_metadata
        }
        query_similarities << score
        embeddings << chunk.embedding
      end

      return [] if candidates.empty?

      # Step 2: Apply MMR selection
      apply_mmr_selection(candidates, query_similarities, embeddings)
    end

    # Apply MMR selection algorithm
    #
    # @param candidates [Array<Hash>] Candidate chunks
    # @param query_similarities [Array<Float>] Similarity scores to query
    # @param embeddings [Array<Array<Float>>] Chunk embeddings
    # @return [Array<Hash>] Selected chunks
    def apply_mmr_selection(candidates, query_similarities, embeddings)
      # Pre-compute similarity matrix
      similarity_matrix = compute_similarity_matrix(embeddings)

      selected_indices = []
      remaining_indices = (0...candidates.size).to_a

      # Select first chunk: most similar to query
      first_idx = query_similarities.each_with_index.max_by { |score, _| score }[1]
      selected_indices << first_idx
      remaining_indices.delete(first_idx)

      # Iteratively select remaining chunks
      target_k = [ top_k, candidates.size ].min

      while selected_indices.size < target_k && remaining_indices.any?
        mmr_scores = []

        remaining_indices.each do |idx|
          similarity_to_query = query_similarities[idx]

          # Get maximum similarity to any selected chunk
          max_sim_to_selected = selected_indices.map { |sel_idx|
            similarity_matrix[idx][sel_idx]
          }.max

          # Calculate MMR score
          mmr_score = calculate_mmr_score(similarity_to_query, max_sim_to_selected)
          mmr_scores << [ idx, mmr_score ]
        end

        # Select chunk with highest MMR score
        best_idx, _best_score = mmr_scores.max_by { |_, score| score }
        selected_indices << best_idx
        remaining_indices.delete(best_idx)
      end

      # Return selected chunks in order of selection
      selected_indices.map { |idx| candidates[idx] }
    end

    # Compute similarity matrix for all candidate embeddings
    #
    # @param embeddings [Array<Array<Float>>] List of embeddings
    # @return [Array<Array<Float>>] Similarity matrix
    def compute_similarity_matrix(embeddings)
      n = embeddings.size
      matrix = Array.new(n) { Array.new(n, 0.0) }

      n.times do |i|
        n.times do |j|
          next if i == j
          matrix[i][j] = cosine_similarity(embeddings[i], embeddings[j])
        end
      end

      matrix
    end

    # Calculate cosine similarity between two vectors
    #
    # @param vec1 [Array<Float>] First vector
    # @param vec2 [Array<Float>] Second vector
    # @return [Float] Cosine similarity score (0 to 1)
    def cosine_similarity(vec1, vec2)
      return 0.0 if vec1.nil? || vec2.nil? || vec1.empty? || vec2.empty?

      dot_product = vec1.zip(vec2).sum { |a, b| a * b }
      magnitude1 = Math.sqrt(vec1.sum { |x| x**2 })
      magnitude2 = Math.sqrt(vec2.sum { |x| x**2 })

      return 0.0 if magnitude1.zero? || magnitude2.zero?

      dot_product / (magnitude1 * magnitude2)
    end

    # Calculate similarity score from embedding (1 - cosine distance = cosine similarity)
    #
    # @param query_embedding [Array<Float>] Query embedding
    # @param doc_embedding [Array<Float>] Document embedding
    # @return [Float] Similarity score
    def calculate_similarity_score(query_embedding, doc_embedding)
      cosine_similarity(query_embedding, doc_embedding)
    end

    # Calculate MMR (Maximal Marginal Relevance) score
    #
    # MMR formula: λ * relevance - (1-λ) * redundancy
    # - λ (lambda): Trade-off parameter (0 to 1)
    #   - Higher λ: Prioritize relevance to query
    #   - Lower λ: Prioritize diversity from selected chunks
    #
    # @param similarity_to_query [Float] Cosine similarity to the query
    # @param max_sim_to_selected [Float] Maximum similarity to already selected chunks
    # @return [Float] MMR score
    def calculate_mmr_score(similarity_to_query, max_sim_to_selected)
      (mmr_lambda * similarity_to_query) - ((1 - mmr_lambda) * max_sim_to_selected)
    end
  end
end
