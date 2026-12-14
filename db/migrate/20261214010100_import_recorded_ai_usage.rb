class ImportRecordedAiUsage < ActiveRecord::Migration[8.1]
  def up
    Ai::ImportUsage.call
  end

  def down
    # Keep accounting evidence when rolling back the import alone.
  end
end
