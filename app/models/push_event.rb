class PushEvent < ApplicationRecord
  ENRICHMENT_STATUSES = %w[pending deferred completed failed].freeze

  belongs_to :ingestion_run, optional: true
  belongs_to :github_actor, optional: true
  belongs_to :github_repository, optional: true

  validates :github_event_id, presence: true, uniqueness: true
  validates :event_type, presence: true
  validates :event_created_at, presence: true
  validates :payload, presence: true
  validates :repository_identifier, :push_identifier, :push_ref, :head_sha, :before_sha, presence: true
  validates :actor_identifier, :actor_api_url, :repository_api_url, presence: true
  validates :enrichment_status, inclusion: { in: ENRICHMENT_STATUSES }

  scope :recent_first, -> { order(event_created_at: :desc, created_at: :desc) }
  scope :pending_enrichment, -> { where(enrichment_status: %w[pending deferred]) }

  def commit_messages
    Array(payload.dig("payload", "commits")).filter_map { |commit| commit["message"] }
  end

  def needs_enrichment?
    github_actor_id.blank? || github_repository_id.blank?
  end

  def mark_enrichment_completed!
    update!(
      enrichment_status: "completed",
      enrichment_attempted_at: Time.current,
      enrichment_error_message: nil
    )
  end

  def mark_enrichment_pending!(message = nil)
    update!(
      enrichment_status: "pending",
      enrichment_attempted_at: Time.current,
      enrichment_error_message: message
    )
  end

  def mark_enrichment_deferred!(message)
    update!(
      enrichment_status: "deferred",
      enrichment_attempted_at: Time.current,
      enrichment_error_message: message
    )
  end

  def mark_enrichment_failed!(message)
    update!(
      enrichment_status: "failed",
      enrichment_attempted_at: Time.current,
      enrichment_error_message: message
    )
  end
end
