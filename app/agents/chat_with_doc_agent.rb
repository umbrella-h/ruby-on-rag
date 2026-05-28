# frozen_string_literal: true

class ChatWithDocAgent < RubyLLM::Agent
  chat_model Chat

  inputs :search_result_info

  instructions { prompt("instructions") }

  tools { search_result_info.tool_available ? [ DocumentSearch ] : [] }

  temperature { ENV.fetch("OPENAI_TEMPERATURE", 0.7).to_f }

  params { { max_tokens: ENV.fetch("OPENAI_MAX_TOKENS", 2000).to_i } }
end
