# frozen_string_literal: true

require "pragmatic_segmenter"

module Rag
  # Chunk Markdown documents while preserving structure
  class MarkdownChunker
    attr_reader :chunk_size, :chunk_overlap, :tokenizer, :language

    # Initialize markdown chunker
    #
    # @param chunk_size [Integer] Maximum tokens per chunk (default from settings or 1500)
    # @param chunk_overlap [Integer] Token overlap between chunks (default from settings or 50)
    # @param language [String] Language code for sentence segmentation (default: 'en')
    def initialize(chunk_size: nil, chunk_overlap: nil, language: "en")
      @chunk_size = chunk_size || ENV.fetch("CHUNK_SIZE", 1500).to_i
      @chunk_overlap = chunk_overlap || ENV.fetch("CHUNK_OVERLAP", 50).to_i
      @language = normalize_language(language)
      @tokenizer = Tiktoken.encoding_for_model("gpt-3.5-turbo")
    end

    # Chunk a markdown document into smaller pieces
    #
    # @param content [String] Markdown document content
    # @param source_file [String] Name of the source file
    # @return [Array<Hash>] List of chunks with metadata
    def chunk_document(content, source_file)
      # Parse document structure
      sections = parse_markdown_structure(content)

      # Create chunks
      chunks = []
      chunk_index = 0

      sections.each do |section|
        section_chunks = chunk_section(
          section[:content],
          section[:heading_path],
          source_file,
          chunk_index
        )
        chunks.concat(section_chunks)
        chunk_index += section_chunks.size
      end

      chunks
    end

    private

    # Count the number of tokens in text
    #
    # @param text [String] Text to count tokens for
    # @return [Integer] Number of tokens
    def count_tokens(text)
      return 0 if text.blank?
      # Ensure valid UTF-8 encoding
      clean_text = text.encode("UTF-8", invalid: :replace, undef: :replace, replace: "")
      tokenizer.encode(clean_text).length
    rescue StandardError => e
      Rails.logger.warn("Token counting failed: #{e.message}, using character length / 4 as estimate")
      text.length / 4
    end

    # Parse markdown into hierarchical sections
    #
    # @param content [String] Markdown content
    # @return [Array<Hash>] List of sections with heading paths
    def parse_markdown_structure(content)
      lines = content.lines
      sections = []
      current_section = { heading_path: "", content: "", level: 0 }
      heading_stack = []

      lines.each do |line|
        # Check if line is a heading (e.g., ## Heading)
        if (match = line.match(/^(\#{1,6})\s+(.+)$/))
          # Save previous section if it has content
          if current_section[:content].strip.present?
            sections << current_section.dup
          end

          # Parse new heading
          level = match[1].length
          heading_text = match[2].strip

          # Update heading stack
          heading_stack = heading_stack[0...level - 1]
          heading_stack << heading_text

          # Start new section
          current_section = {
            heading_path: heading_stack.join(" > "),
            content: "",
            level: level
          }
        else
          # Add line to current section
          current_section[:content] += line
        end
      end

      # Add last section if it has content
      sections << current_section if current_section[:content].strip.present?

      sections
    end



    # Chunk a section into smaller pieces
    #
    # @param content [String] Section content
    # @param heading_path [String] Hierarchical heading path
    # @param source_file [String] Source file name
    # @param start_index [Integer] Starting chunk index
    # @return [Array<Hash>] List of chunks
    def chunk_section(content, heading_path, source_file, start_index)
      cleaned_content = clean_content(content)
      content_token_count = count_tokens(cleaned_content)

      # If section is small enough, return as single chunk
      if content_token_count <= chunk_size
        return [ {
          content: cleaned_content,
          source_file: source_file,
          heading_path: heading_path,
          chunk_index: start_index,
          metadata: {
            token_count: content_token_count,
            is_complete_section: true
          }
        } ]
      end

      # Split into chunks with overlap
      chunks = []
      paragraphs = split_into_paragraphs(cleaned_content)
      current_chunk = ""
      current_index = start_index

      paragraphs.each do |para|
        current_tokens = count_tokens(current_chunk)
        para_tokens = count_tokens(para)

        # If paragraph itself is larger than chunk_size, force split it
        if para_tokens > chunk_size
          # Save current chunk if it has content
          if current_chunk.strip.present?
            chunks << create_chunk(current_chunk.strip, source_file, heading_path, current_index, false)
            current_index += 1
            current_chunk = ""
          end

          # Split the large paragraph into multiple chunks
          clean_para = para.encode("UTF-8", invalid: :replace, undef: :replace, replace: "")
          tokens = tokenizer.encode(clean_para)
          (0...tokens.length).step(chunk_size - chunk_overlap) do |i|
            sub_tokens = tokens[i, chunk_size]
            begin
              sub_text = tokenizer.decode(sub_tokens)
            rescue Tiktoken::UnicodeError => e
              Rails.logger.warn("Failed to decode tokens, using original text slice: #{e.message}")
              # Fallback to character-based splitting
              char_per_token = clean_para.length / tokens.length
              start_char = (i * char_per_token).to_i
              end_char = ((i + chunk_size) * char_per_token).to_i
              sub_text = clean_para[start_char...end_char] || clean_para
            end

            chunks << create_chunk(
              sub_text.strip,
              source_file,
              heading_path,
              current_index,
              false,
              { is_forced_split: true }
            )
            current_index += 1
          end
          next
        end

        # If adding this paragraph exceeds chunk size
        if current_tokens + para_tokens > chunk_size && current_chunk.present?
          # Save current chunk
          chunks << create_chunk(current_chunk.strip, source_file, heading_path, current_index, false)

          # Start new chunk with overlap
          overlap_text = get_overlap_text(current_chunk)
          current_chunk = overlap_text + para + "\n\n"
          current_index += 1
        else
          current_chunk += para + "\n\n"
        end
      end

      # Add last chunk
      if current_chunk.strip.present?
        chunks << create_chunk(current_chunk.strip, source_file, heading_path, current_index, false)
      end

      # Remove any nil chunks (from empty content)
      chunks.compact
    end

    # Create a chunk hash
    #
    # @param content [String] Chunk content
    # @param source_file [String] Source file name
    # @param heading_path [String] Hierarchical heading path
    # @param chunk_index [Integer] Chunk index
    # @param is_complete [Boolean] Whether chunk is a complete section
    # @param extra_metadata [Hash] Additional metadata
    # @return [Hash] Chunk hash
    def create_chunk(content, source_file, heading_path, chunk_index, is_complete, extra_metadata = {})
      # Skip empty content
      return nil if content.blank?

      {
        content: content,
        source_file: source_file,
        heading_path: heading_path,
        chunk_index: chunk_index,
        metadata: {
          token_count: count_tokens(content),
          is_complete_section: is_complete
        }.merge(extra_metadata)
      }
    end

    # Clean and normalize content
    #
    # @param content [String] Raw content
    # @return [String] Cleaned content
    def clean_content(content)
      # Remove TOC markers
      content = content.gsub(/\[\[_TOC_\]\]/, "")

      # Normalize whitespace
      content = content.gsub(/\n{3,}/, "\n\n")

      # Remove leading/trailing whitespace
      content.strip
    end

    # Split content into paragraphs using pragmatic_segmenter for better sentence boundaries
    #
    # @param content [String] Content to split
    # @return [Array<String>] List of paragraphs
    def split_into_paragraphs(content)
      # First split by double newlines to get natural paragraph breaks
      natural_paragraphs = content.split(/\n\n+/).map(&:strip).reject(&:blank?)

      # For each natural paragraph, use pragmatic_segmenter to find sentence boundaries
      # This helps handle cases where a "paragraph" might actually contain multiple sentences
      result = []

      natural_paragraphs.each do |para|
        # Skip if paragraph is too short (likely a heading or list item)
        if para.length < 100
          result << para
          next
        end

        # Use pragmatic_segmenter to split long paragraphs into sentences
        sentences = segment_sentences(para)

        # Group sentences into reasonable paragraph-sized chunks
        current_group = []
        current_length = 0

        sentences.each do |sentence|
          sentence_length = sentence.length

          # If adding this sentence would make the group too long, save current group
          if current_length > 0 && current_length + sentence_length > 500
            result << current_group.join(" ")
            current_group = [ sentence ]
            current_length = sentence_length
          else
            current_group << sentence
            current_length += sentence_length
          end
        end

        # Add remaining sentences
        result << current_group.join(" ") if current_group.any?
      end

      result.reject(&:blank?)
    end

    # Segment text into sentences using pragmatic_segmenter
    #
    # @param text [String] Text to segment
    # @return [Array<String>] List of sentences
    def segment_sentences(text)
      ps = PragmaticSegmenter::Segmenter.new(text: text, language: @language)
      ps.segment
    rescue StandardError => e
      Rails.logger.warn("Sentence segmentation failed: #{e.message}, falling back to simple split")
      # Fallback to simple sentence splitting with both English and Chinese punctuation
      # English: .!? followed by spaces, Chinese: 。！？； with or without spaces
      text.split(/[.!?]+\s+|[。！？；]+/).map(&:strip).reject(&:blank?)
    end

    # Normalize language code for pragmatic_segmenter compatibility
    #
    # @param lang [String] Language code
    # @return [Symbol] Normalized language symbol
    def normalize_language(lang)
      case lang.to_s.downcase
      when "zh", "chinese", "中文"
        :zh  # Chinese
      when "ja", "japanese", "日本語"
        :ja  # Japanese
      when "ko", "korean", "한국어"
        :ko  # Korean
      when "es", "spanish", "español"
        :es  # Spanish
      when "fr", "french", "français"
        :fr  # French
      when "de", "german", "deutsch"
        :de  # German
      else
        :en  # Default to English
      end
    end

    # Get overlap text from the end of current chunk using token-based extraction
    #
    # @param text [String] Text to extract overlap from
    # @return [String] Overlap text
    def get_overlap_text(text)
      # Ensure valid UTF-8 encoding
      clean_text = text.encode("UTF-8", invalid: :replace, undef: :replace, replace: "")
      tokens = tokenizer.encode(clean_text)

      # If text is shorter than overlap, return entire text
      return text if tokens.length <= chunk_overlap

      # Extract last N tokens for overlap
      overlap_tokens = tokens[-chunk_overlap..]
      begin
        overlap_text = tokenizer.decode(overlap_tokens)
      rescue Tiktoken::UnicodeError => e
        Rails.logger.warn("Failed to decode overlap tokens: #{e.message}")
        # Fallback: use last N characters as approximation
        char_count = (clean_text.length * chunk_overlap / tokens.length).to_i
        overlap_text = clean_text[-char_count..] || clean_text
      end

      overlap_text + "\n\n"
    rescue StandardError => e
      Rails.logger.error("Error in get_overlap_text: #{e.message}")
      "\n\n"
    end
  end
end
