class AddStructuredPushFieldsToPushEvents < ActiveRecord::Migration[8.0]
  def up
    change_table :push_events, bulk: true do |t|
      t.bigint :repository_identifier
      t.bigint :push_identifier
      t.string :head_sha
      t.string :before_sha
    end

    execute <<~SQL
      UPDATE push_events
      SET
        repository_identifier = NULLIF(payload #>> '{payload,repository_id}', '')::bigint,
        push_identifier = NULLIF(payload #>> '{payload,push_id}', '')::bigint,
        head_sha = payload #>> '{payload,head}',
        before_sha = payload #>> '{payload,before}'
    SQL

    add_index :push_events, :repository_identifier
    add_index :push_events, :push_identifier
    add_index :push_events, :push_ref
  end

  def down
    remove_index :push_events, :push_ref
    remove_index :push_events, :push_identifier
    remove_index :push_events, :repository_identifier

    change_table :push_events, bulk: true do |t|
      t.remove :repository_identifier, :push_identifier, :head_sha, :before_sha
    end
  end
end
