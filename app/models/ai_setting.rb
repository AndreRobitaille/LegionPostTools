class AiSetting < ApplicationRecord
  belongs_to :organization

  WORKFLOWS = { "minutes" => "Minutes drafts", "history" => "Endeavor history" }.freeze
  STAGES = {
    "minutes" => "Minutes drafts",
    "discovery" => "Search past minutes", "verify_discovery" => "Check past minutes",
    "shared_discovery" => "Find updates across Endeavors", "verify_shared_discovery" => "Check shared updates",
    "summary" => "Write summaries", "verify_summary" => "Check summaries"
  }.freeze
  EFFORTS = %w[low medium high xhigh max].freeze

  def self.for(organization = Organization.first)
    find_or_initialize_by(organization: organization)
  end

  def self.deployment_key
    Rails.application.credentials.openai_access_token.presence || ENV["OPENAI_ACCESS_TOKEN"].presence || ENV["OPENAI_API_KEY"].presence
  end

  def version = persisted? ? lock_version : -1
  def project_limit = monthly_limit && monthly_limit - meeting_reserve

  def active_workflows
    available_workflows.keys.select { |name| installed?(name) && !paused.include?(name) }
  end

  def active_models
    active_workflows.flat_map { |name| stages(name).keys }.index_with { |stage| configuration(stage).fetch("model") }
  end

  def available_workflows
    WORKFLOWS
  end

  def stages(workflow)
    case workflow
    when "minutes" then STAGES.slice(workflow)
    when "history" then STAGES.except("minutes")
    else raise ArgumentError
    end
  end

  def installed?(workflow)
    case workflow
    when "minutes" then true
    when "history" then ENV["ENDEAVOR_HISTORY_ENABLED"] == "1"
    else false
    end
  end

  def configuration(stage)
    defaults = case stage
    when "minutes"
      [ MinutesDraftProviders::Openai::MODEL, MinutesDraftProviders::Openai::REASONING_EFFORT ]
    else
      [ EndeavorHistory::Config.deployment_model(stage), EndeavorHistory::Config.deployment_reasoning(stage) ]
    end
    { "model" => defaults.first, "reasoning" => defaults.last }.merge(overrides.fetch(stage, {}))
  end

  def key_source
    return "Encrypted Post key" if api_key_ciphertext.present?
    self.class.deployment_key.present? ? "Deployment key" : "No key configured"
  end

  def api_key
    return self.class.deployment_key if api_key_ciphertext.blank?

    encryptor.decrypt_and_verify(api_key_ciphertext, purpose: key_purpose)
  rescue ActiveSupport::MessageEncryptor::InvalidMessage
    nil
  end

  def replace_key!(value)
    self.api_key_ciphertext = encryptor.encrypt_and_sign(value, purpose: key_purpose)
  end

  private

  def key_purpose = "openai:organization:#{organization_id}"

  def encryptor
    key = Rails.application.key_generator.generate_key("ai-provider-credential-v1", 32)
    ActiveSupport::MessageEncryptor.new(key, cipher: "aes-256-gcm", serializer: JSON)
  end
end
