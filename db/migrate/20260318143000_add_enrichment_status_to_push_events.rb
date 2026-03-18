class AddEnrichmentStatusToPushEvents < ActiveRecord::Migration[8.0]
  def up
    change_table :push_events, bulk: true do |t|
      t.string :enrichment_status, null: false, default: "pending"
      t.text :enrichment_error_message
      t.datetime :enrichment_attempted_at
    end

    execute <<~SQL
      UPDATE push_events
      SET
        enrichment_status = CASE
          WHEN github_actor_id IS NOT NULL AND github_repository_id IS NOT NULL THEN 'completed'
          WHEN actor_api_url IS NULL OR repository_api_url IS NULL THEN 'failed'
          ELSE 'pending'
        END,
        enrichment_attempted_at = CASE
          WHEN github_actor_id IS NOT NULL AND github_repository_id IS NOT NULL THEN updated_at
          ELSE NULL
        END
    SQL

    add_index :push_events, :enrichment_status
  end

  def down
    remove_index :push_events, :enrichment_status

    change_table :push_events, bulk: true do |t|
      t.remove :enrichment_status, :enrichment_error_message, :enrichment_attempted_at
    end
  end
end
