class CreateHistorySubmissions < ActiveRecord::Migration[8.1]
  EXISTING = %w[manage_settings manage_people manage_meeting_bodies manage_agendas manage_minutes
    approve_minutes attest_minutes record_minutes_approval view_internal_records publish_public_content
    use_mobile_buddy_checks export_buddy_contacts].freeze

  def up
    replace_capabilities(EXISTING + %w[review_history_submissions])

    create_table :history_submissions do |t|
      t.references :organization, null: false, foreign_key: true
      t.uuid :request_id, null: false, index: { unique: true }
      t.string :request_digest, null: false
      t.string :reference, null: false, index: { unique: true }
      t.string :kind, null: false
      t.string :full_name, null: false
      t.string :email, null: false
      t.string :phone
      t.string :credit, null: false
      t.jsonb :details, null: false
      t.string :status, null: false, default: "pending"
      t.references :assigned_to, foreign_key: { to_table: :users }
      t.references :duplicate_of, foreign_key: { to_table: :history_submissions }
      t.string :published_url
      t.integer :lock_version, null: false, default: 0
      t.timestamps
      t.index [ :organization_id, :status, :created_at ]
      t.check_constraint "kind IN ('photos','story','fix','identify')"
      t.check_constraint "status IN ('pending','waiting','accepted','published','declined','duplicate')"
      t.check_constraint "(status = 'duplicate') = (duplicate_of_id IS NOT NULL) AND duplicate_of_id <> id"
      t.check_constraint "(status = 'published') = (published_url IS NOT NULL)"
    end

    create_table :history_documents do |t|
      t.references :history_submission, null: false, foreign_key: true, index: false
      t.integer :position, null: false
      t.string :key, null: false, index: { unique: true }
      t.string :filename, null: false
      t.string :content_type, null: false
      t.integer :byte_size, null: false
      t.string :sha256, null: false
      t.text :caption, null: false
      t.string :origin, null: false
      t.string :license, null: false
      t.string :rights, null: false
      t.timestamps
      t.index [ :history_submission_id, :position ], unique: true
    end

    create_table :history_submission_events do |t|
      t.references :history_submission, null: false, foreign_key: true
      t.references :actor, foreign_key: { to_table: :users }
      t.references :assigned_to, foreign_key: { to_table: :users }
      t.string :action, null: false
      t.text :body
      t.datetime :created_at, null: false
    end

    create_table :history_deliveries do |t|
      t.references :history_submission_event, null: false, foreign_key: true, index: false
      t.string :kind, null: false
      t.string :status, null: false, default: "queued"
      t.uuid :idempotency_key, null: false, default: -> { "gen_random_uuid()" }
      t.integer :attempts, null: false, default: 0
      t.datetime :next_attempt_at, null: false
      t.datetime :delivered_at
      t.string :provider_id
      t.string :failure
      t.datetime :first_attempt_at
      t.string :message_digest
      t.timestamps
      t.index [ :history_submission_event_id, :kind ], unique: true
      t.index [ :status, :next_attempt_at ]
      t.check_constraint "kind IN ('commander','receipt','question')"
      t.check_constraint "status IN ('queued','sent','stopped','cancelled')"
    end
  end

  def down
    replace_capabilities(EXISTING)
    drop_table :history_deliveries
    drop_table :history_submission_events
    drop_table :history_documents
    drop_table :history_submissions
  end

  private

  def replace_capabilities(capabilities)
    { permission_grants: capabilities, position_capability_grants: capabilities - [ "manage_settings" ] }.each do |table, values|
      name = "#{table}_capability_check"
      remove_check_constraint(table, name:)
      add_check_constraint(table, "capability IN (#{values.map { |value| connection.quote(value) }.join(', ')})", name:)
    end
  end
end
