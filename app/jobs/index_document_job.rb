# frozen_string_literal: true

# Job for indexing a single document
class IndexDocumentJob < ApplicationJob
  queue_as :default

  # Index a single document
  #
  # @param document_id [Integer] ID of the document to index
  def perform(document_id)
    document = Document.find_by(id: document_id)

    unless document
      Rails.logger.error("Document not found: #{document_id}")
      return
    end

    Rails.logger.info("Starting indexing for document: #{document.filename} (ID: #{document_id})")

    # Mark as indexing
    document.update!(status: :indexing)

    # Check if file is attached
    unless document.file.attached?
      Rails.logger.error("No file attached for document: #{document.filename}")
      document.update!(status: :failed)
      return
    end

    # Load content from ActiveStorage
    content = document.file.download
    filename = document.filename
    language = document.language || ENV.fetch("DEFAULT_DOCUMENT_LANGUAGE", "zh")

    # Delete existing chunks for this document
    document.document_chunks.destroy_all

    # Process document
    indexer = Rag::DocumentIndexer.new
    chunker = Rag::MarkdownChunker.new(language: language)
    chunks = chunker.chunk_document(content, filename)

    Rails.logger.info("Chunked #{filename}: #{chunks.size} chunks (language: #{language})")

    # Generate embeddings
    chunks_with_embeddings = indexer.embedding_service.embed_chunks(chunks)

    # Store chunks
    chunks_with_embeddings.each do |chunk|
      DocumentChunk.create!(
        document: document,
        content: chunk[:content],
        embedding: chunk[:embedding],
        heading_path: chunk[:heading_path],
        chunk_index: chunk[:chunk_index],
      )
    end

    # Mark as indexed
    document.update!(status: :indexed, indexed_at: Time.current)

    Rails.logger.info("Successfully indexed #{filename}: #{chunks_with_embeddings.size} chunks")
  rescue StandardError => e
    Rails.logger.error("Failed to index document #{document_id}: #{e.message}")
    Rails.logger.error(e.backtrace.first(10).join("\n"))

    # Mark as failed
    if document
      document.update!(status: :failed)
    end

    raise
  end
end
