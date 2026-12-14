class AiModelCheckJob < ApplicationJob
  queue_as :background

  def perform
    return unless Organization.exists?

    review = Ai::CatalogReview.call
    Organization.find_each do |organization|
      AiModelCheck.refresh(organization)
      now = Time.current
      attributes = { review_attempted_at: now }
      attributes.merge!(review, reviewed_at: now) if review
      AiModelCheck.find_or_initialize_by(organization:).update!(attributes)
    end
  end
end
