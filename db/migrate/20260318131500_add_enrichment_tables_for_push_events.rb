class AddEnrichmentTablesForPushEvents < ActiveRecord::Migration[8.0]
  def up
    create_table :github_actors do |t|
      t.bigint :github_actor_id
      t.string :login, null: false
      t.string :api_url, null: false
      t.string :html_url
      t.string :avatar_url
      t.string :profile_type
      t.jsonb :payload, null: false, default: {}
      t.datetime :enriched_at, null: false

      t.timestamps
    end

    add_index :github_actors, :api_url, unique: true
    add_index :github_actors, :github_actor_id, unique: true

    create_table :github_repositories do |t|
      t.bigint :repository_identifier
      t.string :full_name, null: false
      t.string :api_url, null: false
      t.string :html_url
      t.text :description
      t.boolean :private
      t.boolean :fork
      t.string :language
      t.integer :stargazers_count
      t.integer :forks_count
      t.integer :watchers_count
      t.integer :open_issues_count
      t.string :default_branch
      t.jsonb :payload, null: false, default: {}
      t.datetime :enriched_at, null: false

      t.timestamps
    end

    add_index :github_repositories, :api_url, unique: true
    add_index :github_repositories, :repository_identifier, unique: true

    change_table :push_events, bulk: true do |t|
      t.bigint :actor_identifier
      t.string :actor_api_url
      t.string :repository_api_url
      t.references :github_actor, foreign_key: true
      t.references :github_repository, foreign_key: true
    end

    add_index :push_events, :actor_identifier
    add_index :push_events, :actor_api_url
    add_index :push_events, :repository_api_url

    execute <<~SQL
      UPDATE push_events
      SET
        actor_identifier = NULLIF(payload #>> '{actor,id}', '')::bigint,
        actor_api_url = payload #>> '{actor,url}',
        repository_api_url = payload #>> '{repo,url}'
    SQL
  end

  def down
    remove_index :push_events, :repository_api_url
    remove_index :push_events, :actor_api_url
    remove_index :push_events, :actor_identifier

    remove_reference :push_events, :github_actor, foreign_key: true
    remove_reference :push_events, :github_repository, foreign_key: true

    change_table :push_events, bulk: true do |t|
      t.remove :actor_identifier, :actor_api_url, :repository_api_url
    end

    drop_table :github_repositories
    drop_table :github_actors
  end
end
