class CreateAiManagement < ActiveRecord::Migration[8.1]
  def change
    create_table :ai_settings do |t|
      t.references :organization, null: false, foreign_key: true, index: { unique: true }
      t.decimal :monthly_limit, precision: 12, scale: 2
      t.string :paused, array: true, default: [], null: false
      t.jsonb :overrides, null: false, default: {}
      t.text :api_key_ciphertext
      t.integer :lock_version, null: false, default: 0
      t.timestamps
      t.check_constraint "monthly_limit >= 0"
    end

    create_table :ai_setting_changes do |t|
      t.references :organization, null: false, foreign_key: true
      t.references :actor, null: false, foreign_key: { to_table: :users }
      t.string :action, null: false
      t.jsonb :details, null: false, default: {}
      t.timestamps
    end

    create_table :ai_attempts do |t|
      t.references :organization, null: false, foreign_key: true, index: false
      t.bigint :actor_id
      t.string :workflow, :stage, :purpose, :model, :status, null: false
      t.string :reasoning, :reason, :request_id, :response_id
      t.bigint :source_id, null: false
      t.integer :sequence, null: false, default: 0
      t.date :period, null: false
      t.jsonb :rates, null: false, default: {}
      t.decimal :reservation, :estimated, :confirmed, precision: 18, scale: 9
      t.integer :input_tokens, :output_tokens, :cached_input_tokens, :cache_write_tokens, :reasoning_tokens, :total_tokens
      t.boolean :historical, null: false, default: false
      t.timestamps
      t.index [ :organization_id, :period ]
      t.index [ :workflow, :source_id, :sequence ], unique: true
      t.check_constraint "reservation >= 0 AND estimated >= 0 AND confirmed >= 0"
    end
  end
end
