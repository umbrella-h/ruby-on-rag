# frozen_string_literal: true

module Rag
  # Service for indexing and reindexing documents with embeddings
  class DocumentIndexer
    attr_reader :embedding_service

    # Initialize document indexer
    def initialize
      @embedding_service = EmbeddingService.new
    end

    # Index all pending documents (created status)
    #
    # @return [Hash] Indexing results with counts and statistics
    def index_all_documents
      pending_documents = Document.pending_docs

      if pending_documents.empty?
        Rails.logger.info("No pending documents to index")
        return {
          message: "All documents are already up to date",
          indexed_count: 0,
          total_chunks: 0,
          failed_files: []
        }
      end

      Rails.logger.info("Found #{pending_documents.size} pending documents to index")

      # Load documents from ActiveStorage
      documents = load_documents_from_records(pending_documents)

      # Index documents
      index_documents(documents)
    end

    # Reindex specific documents by document IDs
    #
    # @param document_ids [Array<Integer, String>] List of document IDs to reindex
    # @return [Hash] Reindexing results with counts and statistics
    def reindex_documents(document_ids)
      Rails.logger.info("Starting selective reindex for #{document_ids.size} documents...")

      documents = Document.where(id: document_ids)

      if documents.empty?
        Rails.logger.warn("No documents found for given IDs")
        return {
          message: "No documents found",
          reindexed_count: 0,
          failed_count: document_ids.size,
          failed_files: []
        }
      end

      # Check for attached files
      documents_with_files = documents.select { |doc| doc.file.attached? }
      failed_files = documents.reject { |doc| doc.file.attached? }.map(&:filename)

      if failed_files.any?
        Rails.logger.warn("Documents without attached files: #{failed_files.join(', ')}")
      end

      if documents_with_files.empty?
        return {
          message: "No documents with attached files to reindex",
          reindexed_count: 0,
          failed_count: failed_files.size,
          failed_files: failed_files
        }
      end

      # Load documents from ActiveStorage
      documents_to_process = load_documents_from_records(documents_with_files)

      if documents_to_process.empty?
        return {
          message: "No valid documents to index",
          reindexed_count: 0,
          failed_count: failed_files.size,
          failed_files: failed_files
        }
      end

      # Index documents
      result = index_documents(documents_to_process, reindex: true)

      {
        message: "Successfully reindexed #{result[:indexed_count]} documents with #{result[:total_chunks]} chunks",
        reindexed_count: result[:indexed_count],
        total_chunks: result[:total_chunks],
        failed_count: failed_files.size + result[:failed_files].size,
        failed_files: failed_files + result[:failed_files]
      }
    rescue StandardError => e
      Rails.logger.error("Selective reindex failed: #{e.message}")
      {
        message: "Reindex failed: #{e.message}",
        reindexed_count: 0,
        failed_count: document_ids.size,
        failed_files: []
      }
    end

    # Get indexing statistics
    #
    # @return [Hash] Statistics about indexed documents
    def get_statistics
      total_chunks = DocumentChunk.count
      total_documents = Document.count

      files_stats = DocumentChunk.joins(:document)
                                 .group("documents.filename")
                                 .select("documents.filename as filename, COUNT(*) as chunk_count")
                                 .order("chunk_count DESC")
                                 .map { |result| { file: result.filename, chunks: result.chunk_count } }

      {
        total_chunks: total_chunks,
        total_documents: total_documents,
        total_files: files_stats.size,
        files: files_stats
      }
    end

    private

    # Load documents content from ActiveStorage
    #
    # @param document_records [Array<Document>] List of Document records
    # @return [Array<Array>] List of [filename, content] pairs
    def load_documents_from_records(document_records)
      documents = []

      Rails.logger.info("Loading #{document_records.size} documents from ActiveStorage...")
      document_records.each_with_index do |document, index|
        begin
          unless document.file.attached?
            Rails.logger.warn("[#{index + 1}/#{document_records.size}] No file attached: #{document.filename}")
            next
          end

          content = document.file.download

          if content.strip.present?
            documents << [ document.filename, content ]
            Rails.logger.info("[#{index + 1}/#{document_records.size}] Loaded #{document.filename}")
          else
            Rails.logger.warn("Skipped empty file: #{document.filename}")
          end
        rescue StandardError => e
          Rails.logger.error("Error loading #{document.filename}: #{e.message}")
        end
      end

      Rails.logger.info("Loaded #{documents.size} documents")
      documents
    end

    # Index documents: chunk, embed, and store
    # Process each document individually for better progress tracking and fault tolerance
    #
    # @param documents [Array<Array>] List of [filename, content] pairs
    # @param reindex [Boolean] Whether this is a reindex operation
    # @return [Hash] Indexing results
    def index_documents(documents, reindex: false)
      return { indexed_count: 0, total_chunks: 0, failed_files: [] } if documents.empty?

      start_time = Time.now
      total_chunks = 0
      indexed_count = 0
      failed_files = []

      Rails.logger.info("Indexing #{documents.size} documents (processing one at a time with immediate storage)...")

      documents.each_with_index do |(filename, content), index|
        doc_start = Time.now

        begin
          Rails.logger.info("[#{index + 1}/#{documents.size}] Processing: #{filename}...")

          # Get document record and language
          document = Document.find_by(filename: filename)
          language = document&.language || ENV.fetch("DEFAULT_DOCUMENT_LANGUAGE", "zh")

          # Step 1: Chunk this document
          chunker = MarkdownChunker.new(language: language)
          chunks = chunker.chunk_document(content, filename)
          Rails.logger.info("  ✓ Chunked: #{chunks.size} chunks (language: #{language})")

          # Step 2: Generate embeddings for these chunks
          chunks_with_embeddings = embedding_service.embed_chunks(chunks)

          # Step 3: Store immediately
          store_chunks(chunks_with_embeddings)

          # Update counters
          total_chunks += chunks_with_embeddings.size
          indexed_count += 1

          doc_time = (Time.now - doc_start).round(2)
          Rails.logger.info("[#{index + 1}/#{documents.size}] Indexed #{filename} (#{chunks_with_embeddings.size} chunks, #{doc_time}s)")

        rescue StandardError => e
          Rails.logger.error("[#{index + 1}/#{documents.size}] Failed: #{filename} - #{e.message}")
          failed_files << filename
        end
      end

      total_time = (Time.now - start_time).round(2)
      Rails.logger.info("Successfully indexed #{indexed_count}/#{documents.size} documents with #{total_chunks} chunks (Total: #{total_time}s)")

      if failed_files.any?
        Rails.logger.warn("Failed files: #{failed_files.join(', ')}")
      end

      Rails.logger.info("Successfully indexed #{indexed_count} documents with #{total_chunks} chunks")

      {
        indexed_count: indexed_count,
        total_chunks: total_chunks,
        failed_files: failed_files
      }
    rescue StandardError => e
      Rails.logger.error("Indexing failed: #{e.message}")
      Rails.logger.error(e.backtrace.first(5).join("\n"))
      raise
    end

    # Store chunks in database
    #
    # @param chunks [Array<Hash>] List of chunks with embeddings
    def store_chunks(chunks)
      # Validate chunks before storing
      chunks.each_with_index do |chunk, index|
        if chunk[:content].blank?
          Rails.logger.warn("Chunk #{index} has blank content, skipping")
          next
        end

        if chunk[:embedding].blank? || chunk[:embedding].size != 1536
          Rails.logger.error("Chunk #{index} has invalid embedding (size: #{chunk[:embedding]&.size || 0}), skipping")
          next
        end
      end

      # Filter out invalid chunks
      valid_chunks = chunks.select do |chunk|
        chunk[:content].present? && chunk[:embedding].present? && chunk[:embedding].size == 1536
      end

      Rails.logger.info("Valid chunks to store: #{valid_chunks.size}/#{chunks.size}")

      # Group chunks by source file
      chunks_by_file = valid_chunks.group_by { |chunk| chunk[:source_file] }

      # Process each document separately to trigger immediate broadcasts for UI updates
      chunks_by_file.each do |filename, file_chunks|
        ActiveRecord::Base.transaction do
          # Find existing Document (should already exist from scan phase)
          document = Document.find_by!(filename: filename)

          # Delete existing chunks for this document (for reindexing)
          document.document_chunks.destroy_all

          # Create DocumentChunks
          file_chunks.each do |chunk|
            DocumentChunk.create!(
              document: document,
              content: chunk[:content],
              heading_path: chunk[:heading_path],
              chunk_index: chunk[:chunk_index],
              chunk_metadata: chunk[:metadata],
              embedding: chunk[:embedding]
            )
          end

          # Mark document as indexed (will trigger broadcast after transaction commits)
          document.mark_indexed!
          Rails.logger.info("Indexed: #{filename} (#{file_chunks.size} chunks)")
        end
      end
    rescue StandardError => e
      Rails.logger.error("Failed to store chunks: #{e.message}")
      Rails.logger.error("First invalid chunk example: #{chunks.find { |c| c[:content].blank? || c[:embedding].blank? }}")
      raise
    end
  end
end
