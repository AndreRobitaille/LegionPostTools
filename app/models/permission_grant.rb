class PermissionGrant < ApplicationRecord
  CAPABILITIES = %w[
    publish_public_content
    review_history_submissions
    manage_settings
    manage_people
    use_mobile_buddy_checks
    export_buddy_contacts
    manage_meeting_bodies
    manage_agendas
    manage_minutes
    approve_minutes
    attest_minutes
    record_minutes_approval
    view_internal_records
  ].freeze

  GROUPS = [
    [ "Administration", %w[manage_settings manage_people] ],
    [ "Buddy Checks", %w[use_mobile_buddy_checks export_buddy_contacts] ],
    [ "Meetings", %w[manage_meeting_bodies manage_agendas manage_minutes] ],
    [ "Approvals", %w[approve_minutes attest_minutes record_minutes_approval] ],
    [ "Records", %w[view_internal_records] ],
    [ "Public website", %w[publish_public_content review_history_submissions] ]
  ].freeze

  LABELS = {
    "review_history_submissions" => "Review private History submissions",
    "publish_public_content" => "Publish public website content",
    "manage_settings" => "Manage app settings",
    "manage_people" => "Manage people and accounts",
    "use_mobile_buddy_checks" => "Use the Buddy Checks iPhone pilot",
    "export_buddy_contacts" => "Copy permitted Buddy Check contacts to personal Contacts",
    "manage_meeting_bodies" => "Manage meeting types",
    "manage_agendas" => "Prepare agendas",
    "manage_minutes" => "Draft minutes",
    "approve_minutes" => "Send minutes to Adjutant",
    "attest_minutes" => "Attest minutes as Adjutant",
    "record_minutes_approval" => "Record membership approval of minutes",
    "view_internal_records" => "View internal meeting records"
  }.freeze

  # Capabilities a manage_settings admin implicitly holds so they can act as the
  # tool's tech support. Deliberately excludes the identity-bound official acts
  # (approve_minutes, attest_minutes, record_minutes_approval). Those require
  # either the configured current Post office or a deliberate personal grant.
  # See docs/superpowers/specs/2026-07-13-admin-hub-reorganization-design.md.
  IMPLIED_BY_MANAGE_SETTINGS = %w[
    manage_people
    manage_meeting_bodies
    manage_agendas
    manage_minutes
    view_internal_records
  ].freeze

  belongs_to :user

  validates :capability, presence: true, inclusion: { in: CAPABILITIES }, uniqueness: { scope: :user_id }
end
