class AddAvatarObjectStorageFieldsToGithubActors < ActiveRecord::Migration[8.0]
  def change
    change_table :github_actors, bulk: true do |t|
      t.string :avatar_source_url
      t.string :avatar_storage_key
      t.string :avatar_content_type
      t.integer :avatar_byte_size
      t.datetime :avatar_stored_at
    end

    add_index :github_actors, :avatar_storage_key, unique: true
  end
end
