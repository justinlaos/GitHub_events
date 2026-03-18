class CreateIngestionRuns < ActiveRecord::Migration[8.0]
  def change
    create_table :ingestion_runs do |t|
      t.string :source, null: false
      t.string :status, null: false
      t.integer :records_processed, null: false, default: 0
      t.datetime :started_at, null: false
      t.datetime :finished_at

      t.timestamps
    end
  end
end
