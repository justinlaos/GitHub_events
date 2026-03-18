class IngestionRun < ApplicationRecord
  has_many :push_events, dependent: :nullify

  validates :source, :status, :started_at, presence: true

  scope :recent_first, -> { order(created_at: :desc) }

  def finish!(records_processed:)
    update!(
      status: "completed",
      records_processed: records_processed,
      finished_at: Time.current,
      error_message: nil
    )
  end

  def fail!(error)
    update!(
      status: "failed",
      finished_at: Time.current,
      error_message: "#{error.class}: #{error.message}"
    )
  end
end
