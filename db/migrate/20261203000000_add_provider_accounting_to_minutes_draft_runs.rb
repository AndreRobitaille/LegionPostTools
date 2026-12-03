class AddProviderAccountingToMinutesDraftRuns < ActiveRecord::Migration[8.1]
  def change
    add_column :minutes_draft_runs, :provider_status, :string
    add_column :minutes_draft_runs, :provider_terminal_reason, :string
    add_column :minutes_draft_runs, :cached_input_tokens, :integer
    add_column :minutes_draft_runs, :cache_write_tokens, :integer
  end
end
