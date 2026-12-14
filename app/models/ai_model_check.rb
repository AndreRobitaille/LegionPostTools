class AiModelCheck < ApplicationRecord
  belongs_to :organization

  def self.stamp(key)
    return if key.blank?

    OpenSSL::HMAC.hexdigest("SHA256", Rails.application.key_generator.generate_key("ai-model-check"), key)
  end

  def connection_status(key)
    return :missing if key.blank?
    return :unchecked if checked_at.nil? || key_stamp != self.class.stamp(key)
    return :failed if checked_at != listed_at
    return :stale if listed_at < 8.days.ago

    :listed
  end

  def new_families
    available.grep(/\Agpt-\d+(?:\.\d+)?-(?:astra|sol|terra)\z/).reject do |model|
      family = model.split("-").last
      version = ->(id) { Gem::Version.new(id.split("-").second) }
      Ai::Pricing::RATES.keys.any? { |id| id.end_with?("-#{family}") && version.call(id) >= version.call(model) }
    end
  end

  def review_stale? = !reviewed_at || reviewed_at != review_attempted_at || reviewed_at < 8.days.ago

  def self.refresh(organization)
    key = AiSetting.for(organization).api_key
    started = Time.current
    models = Ai::Connection.models(key)
    organization.with_lock do
      return false if key != AiSetting.for(organization).api_key

      find_or_initialize_by(organization:).record(key, models, started)
    end
  end

  def record(key, models, started)
    return false if checked_at && checked_at > started

    stamp = self.class.stamp(key)
    assign_attributes(available: [], listed_at: nil) if key_stamp != stamp
    if models
      self.available = models.uniq.grep(/\Agpt-\d+(?:\.\d+)?-[a-z]+(?:-\d{4}-\d\d-\d\d)?\z/).first(200)
      self.listed_at = started
    elsif listed_at == started
      self.listed_at = nil
    end
    update!(key_stamp: stamp, checked_at: started)
    !models.nil?
  end
end
