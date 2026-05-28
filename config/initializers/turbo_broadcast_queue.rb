Rails.application.config.to_prepare do
  Turbo::Streams::ActionBroadcastJob.queue_as :high_priority
end
