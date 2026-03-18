# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.0].define(version: 2026_03_18_152000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "github_actors", force: :cascade do |t|
    t.bigint "github_actor_id"
    t.string "login", null: false
    t.string "api_url", null: false
    t.string "html_url"
    t.string "avatar_url"
    t.string "profile_type"
    t.jsonb "payload", default: {}, null: false
    t.datetime "enriched_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "avatar_source_url"
    t.string "avatar_storage_key"
    t.string "avatar_content_type"
    t.integer "avatar_byte_size"
    t.datetime "avatar_stored_at"
    t.index ["api_url"], name: "index_github_actors_on_api_url", unique: true
    t.index ["avatar_storage_key"], name: "index_github_actors_on_avatar_storage_key", unique: true
    t.index ["github_actor_id"], name: "index_github_actors_on_github_actor_id", unique: true
  end

  create_table "github_repositories", force: :cascade do |t|
    t.bigint "repository_identifier"
    t.string "full_name", null: false
    t.string "api_url", null: false
    t.string "html_url"
    t.text "description"
    t.boolean "private"
    t.boolean "fork"
    t.string "language"
    t.integer "stargazers_count"
    t.integer "forks_count"
    t.integer "watchers_count"
    t.integer "open_issues_count"
    t.string "default_branch"
    t.jsonb "payload", default: {}, null: false
    t.datetime "enriched_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["api_url"], name: "index_github_repositories_on_api_url", unique: true
    t.index ["repository_identifier"], name: "index_github_repositories_on_repository_identifier", unique: true
  end

  create_table "ingestion_runs", force: :cascade do |t|
    t.string "source", null: false
    t.string "status", null: false
    t.integer "records_processed", default: 0, null: false
    t.datetime "started_at", null: false
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "error_message"
  end

  create_table "push_events", force: :cascade do |t|
    t.bigint "ingestion_run_id"
    t.string "github_event_id", null: false
    t.string "event_type", null: false
    t.string "repository_name"
    t.string "actor_login"
    t.string "push_ref"
    t.integer "commit_count", default: 0, null: false
    t.datetime "event_created_at", null: false
    t.jsonb "payload", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "repository_identifier"
    t.bigint "push_identifier"
    t.string "head_sha"
    t.string "before_sha"
    t.bigint "actor_identifier"
    t.string "actor_api_url"
    t.string "repository_api_url"
    t.bigint "github_actor_id"
    t.bigint "github_repository_id"
    t.string "enrichment_status", default: "pending", null: false
    t.text "enrichment_error_message"
    t.datetime "enrichment_attempted_at"
    t.index ["actor_api_url"], name: "index_push_events_on_actor_api_url"
    t.index ["actor_identifier"], name: "index_push_events_on_actor_identifier"
    t.index ["enrichment_status"], name: "index_push_events_on_enrichment_status"
    t.index ["event_created_at"], name: "index_push_events_on_event_created_at"
    t.index ["github_actor_id"], name: "index_push_events_on_github_actor_id"
    t.index ["github_event_id"], name: "index_push_events_on_github_event_id", unique: true
    t.index ["github_repository_id"], name: "index_push_events_on_github_repository_id"
    t.index ["ingestion_run_id"], name: "index_push_events_on_ingestion_run_id"
    t.index ["push_identifier"], name: "index_push_events_on_push_identifier"
    t.index ["push_ref"], name: "index_push_events_on_push_ref"
    t.index ["repository_api_url"], name: "index_push_events_on_repository_api_url"
    t.index ["repository_identifier"], name: "index_push_events_on_repository_identifier"
  end

  add_foreign_key "push_events", "github_actors"
  add_foreign_key "push_events", "github_repositories"
  add_foreign_key "push_events", "ingestion_runs"
end
