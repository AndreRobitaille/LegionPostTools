class AiSettingChange < ApplicationRecord
  belongs_to :organization
  belongs_to :actor, class_name: "User"

  def readonly? = persisted?
end
