RubyLLM.configure do |config|
  config.openai_api_key = ENV.fetch("OPENAI_API_KEY", Rails.application.credentials.dig(:openai_api_key))

  # Default models from environment variables
  config.default_model = ENV.fetch("OPENAI_CHAT_MODEL", "gpt-4o-mini")
  config.default_embedding_model = ENV.fetch("OPENAI_EMBEDDING_MODEL", "text-embedding-3-small")

  # Use the new association-based acts_as API (recommended)
  config.use_new_acts_as = true
end
