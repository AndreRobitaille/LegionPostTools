class AddAiPlanning < ActiveRecord::Migration[8.1]
  def up
    add_column :ai_settings, :meeting_reserve, :decimal, precision: 12, scale: 2, null: false, default: 0
    add_check_constraint :ai_settings, "meeting_reserve >= 0 AND (meeting_reserve = 0 OR (monthly_limit IS NOT NULL AND meeting_reserve <= monthly_limit))",
      name: "ai_settings_protected_allowance"
    add_reference :ai_settings, :access_office, foreign_key: { to_table: :position_titles, on_delete: :nullify }
    add_reference :ai_settings, :billing_office, foreign_key: { to_table: :position_titles, on_delete: :nullify }
    create_table :ai_model_checks do |t|
      t.references :organization, null: false, foreign_key: true, index: { unique: true }
      t.string :key_stamp
      t.datetime :checked_at, :listed_at, :reviewed_at, :review_attempted_at
      t.string :available, :price_changes, array: true, null: false, default: []
      t.jsonb :retirements, null: false, default: {}
      t.timestamps
    end

    add_column :ai_attempts, :meeting_id, :bigint
    add_column :ai_attempts, :task_id, :bigint
    add_column :ai_attempts, :project, :boolean, null: false, default: false
    add_index :ai_attempts, [ :organization_id, :meeting_id ]
    add_index :ai_attempts, [ :organization_id, :workflow, :task_id ]
    execute <<~SQL
      UPDATE ai_attempts a SET meeting_id = m.meeting_id
      FROM minutes_draft_runs d JOIN meeting_minutes m ON m.id = d.meeting_minutes_id
      WHERE a.workflow = 'minutes' AND a.source_id = d.id AND a.organization_id = m.organization_id;

      UPDATE ai_attempts a SET
        task_id = COALESCE((e.metadata->>'retry_root_id')::bigint, a.source_id),
        project = COALESCE(e.metadata->>'trigger' IN ('manual','backfill'), false),
        meeting_id = CASE WHEN e.metadata->>'trigger' = 'attestation' THEN m.meeting_id END
      FROM endeavor_history_events e JOIN endeavors d ON e.endeavor_id = d.id
      LEFT JOIN endeavor_history_events r ON r.endeavor_id = e.endeavor_id AND r.action = 'attestation_requested'
        AND r.id::text = e.metadata->>'attestation_request_id'
      LEFT JOIN minutes_revisions v ON v.id::text = COALESCE(r.metadata->>'revision_id', e.metadata->>'shared_revision_id')
      LEFT JOIN meeting_minutes m ON m.id = v.meeting_minutes_id AND m.organization_id = d.organization_id
      WHERE e.action = 'requested' AND e.endeavor_history_run_id = a.source_id
        AND a.workflow = 'history' AND a.organization_id = d.organization_id;
    SQL
  end

  def down
    remove_column :ai_attempts, :project
    remove_column :ai_attempts, :task_id
    remove_column :ai_attempts, :meeting_id
    drop_table :ai_model_checks
    remove_reference :ai_settings, :access_office
    remove_reference :ai_settings, :billing_office
    remove_column :ai_settings, :meeting_reserve
  end
end
