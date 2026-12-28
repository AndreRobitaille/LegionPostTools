class HistorySubmission < ApplicationRecord
  KINDS = { "photos" => "Photo or document", "story" => "Story or memory", "fix" => "Correction", "identify" => "Photo identification" }.freeze
  STATUSES = {
    "pending" => "Needs review", "waiting" => "Waiting for a reply", "accepted" => "Ready for website editor",
    "published" => "Published", "declined" => "Declined", "duplicate" => "Duplicate"
  }.freeze
  OPEN = %w[pending waiting accepted].freeze
  SOURCES = { "witness" => "Firsthand", "family" => "Family account", "scan" => "Attached file",
    "print" => "Printed record", "web" => "Website" }.freeze

  belongs_to :organization
  belongs_to :assigned_to, class_name: "User", optional: true
  belongs_to :duplicate_of, class_name: "HistorySubmission", optional: true
  has_many :documents, -> { order(:position) }, class_name: "HistoryDocument", dependent: :restrict_with_exception
  has_many :events, -> { order(:id) }, class_name: "HistorySubmissionEvent", dependent: :restrict_with_exception
  has_many :deliveries, through: :events

  attr_readonly :organization_id, :request_id, :request_digest, :reference, :kind, :full_name, :email, :phone, :credit, :details
  scope :open_work, -> { where(status: OPEN) }

  def open?
    status.in?(OPEN)
  end

  def current_question
    events.where(action: "question").last if status == "waiting"
  end
end
