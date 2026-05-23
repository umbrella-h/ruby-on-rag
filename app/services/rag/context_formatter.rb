# frozen_string_literal: true

module Rag
  # Format retrieved chunks into context for LLM and extract source information
  module ContextFormatter
    module_function

    # Format retrieved chunks into context for LLM
    #
    # @param chunks [Array<Hash>] List of retrieved chunk dictionaries
    # @return [String] Formatted context string
    #
    # @example Output format
    #   [Source 1]
    #   File: doc.md
    #   Section: Section Title > Subsection
    #   Relevance: 0.85
    #
    #   Content:
    #   content...
    #   ---
    #   [Source 2]
    #   ...
    def format_for_llm(chunks)
      return "No relevant documents found." if chunks.blank?

      context_parts = chunks.each_with_index.map do |chunk, i|
        source = chunk[:source_file]
        heading = chunk[:heading_path].to_s.strip
        content = chunk[:content]
        score = chunk[:similarity_score]

        context_part = "[Source #{i + 1}]\n"
        context_part += "File: #{source}\n"
        context_part += "Section: #{heading}\n" if heading.present?
        context_part += "Relevance: #{format('%.2f', score)}\n\n"
        context_part += "Content:\n#{content}"

        context_part
      end

      context_parts.join("\n\n---\n\n")
    end

    # Extract source information from chunks
    #
    # @param chunks [Array<Hash>] List of retrieved chunk dictionaries
    # @return [Array<Hash>] List of source dictionaries with chunk_id, document_id, file, heading, and score
    def extract_sources(chunks)
      chunks.uniq { |chunk| chunk[:chunk_id] }.map do |chunk|
        {
          chunk_id: chunk[:chunk_id],
          document_id: chunk[:document_id],
          filename: chunk[:source_file],
          heading: chunk[:heading_path],
          relevance_score: chunk[:similarity_score].round(3)
        }
      end
    end
  end
end
