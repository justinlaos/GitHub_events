class CreatePushEventsAndExtendIngestionRuns < ActiveRecord::Migration[8.0]
  def change
    change_table :ingestion_runs, bulk: true do |t|
      t.text :error_message
    end

    create_table :push_events do |t|
      t.references :ingestion_run, foreign_key: true
      t.string :github_event_id, null: false
      t.string :event_type, null: false
      t.string :repository_name
      t.string :actor_login
      t.string :push_ref
      t.integer :commit_count, null: false, default: 0
      t.datetime :event_created_at, null: false
      t.jsonb :payload, null: false, default: {}

      t.timestamps
    end

    add_index :push_events, :github_event_id, unique: true
    add_index :push_events, :event_created_at
  end
end
