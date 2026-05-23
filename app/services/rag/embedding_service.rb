# frozen_string_literal: true

module Rag
  # Service for generating embeddings for text content
  class EmbeddingService
    attr_reader :batch_size, :embedding_model

    # Initialize embedding service
    #
    # @param batch_size [Integer] Number of texts to process in one batch (default from ENV or 100)
    # @param embedding_model [String] OpenAI embedding model to use (default from ENV)
    def initialize(batch_size: nil, embedding_model: nil)
      @batch_size = batch_size || ENV.fetch("EMBEDDING_BATCH_SIZE", 100).to_i
      @embedding_model = embedding_model || ENV.fetch("OPENAI_EMBEDDING_MODEL", "text-embedding-3-small")
    end

    # Generate embedding for a single text
    #
    # @param text [String] Text to embed
    # @return [Array<Float>] Embedding vector
    def generate_embedding(text)
      return [] if text.blank?

      response = RubyLLM.embed(text, model: embedding_model)
      response.vectors
    rescue StandardError => e
      Rails.logger.error("Failed to generate embedding: #{e.message}")
      raise
    end

    # Generate embeddings for multiple texts in batches
    #
    # @param texts [Array<String>] List of texts to embed
    # @return [Array<Array<Float>>] List of embedding vectors
    def generate_embeddings_batch(texts)
      return [] if texts.blank?

      embeddings = []
      total_batches = (texts.size.to_f / batch_size).ceil

      Rails.logger.info("Generating embeddings for #{texts.size} texts in #{total_batches} batches...")

      texts.each_slice(batch_size).with_index do |batch, index|
        Rails.logger.info("Processing batch #{index + 1}/#{total_batches} (#{embeddings.size}/#{texts.size} completed)")

        batch.each_with_index do |text, batch_index|
          current_index = (index * batch_size) + batch_index + 1

          embedding = generate_embedding(text)
          embeddings << embedding

          if current_index % 10 == 0 || current_index == texts.size
            Rails.logger.info("Processed #{current_index}/#{texts.size} chunks")
          end
        end
      end

      Rails.logger.info("Successfully generated #{embeddings.size} embeddings")
      embeddings
    rescue StandardError => e
      Rails.logger.error("Batch embedding generation failed: #{e.message}")
      raise
    end

    # Generate embeddings for chunks and return updated chunks with embeddings
    #
    # @param chunks [Array<Hash>] List of chunks from MarkdownChunker
    # @return [Array<Hash>] Chunks with :embedding key added
    def embed_chunks(chunks)
      return [] if chunks.blank?

      texts = chunks.map { |chunk| chunk[:content] }
      embeddings = generate_embeddings_batch(texts)

      chunks.each_with_index do |chunk, index|
        embedding = embeddings[index]

        # Validate embedding
        if embedding.blank? || !embedding.is_a?(Array) || embedding.size != 1536
          Rails.logger.error("Invalid embedding for chunk #{index}: size=#{embedding&.size || 0}")
          chunk[:embedding] = nil
        else
          chunk[:embedding] = embedding
        end
      end

      chunks
    end
  end
end
