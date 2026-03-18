class GithubActor < ApplicationRecord
  has_many :push_events, dependent: :nullify

  validates :login, :api_url, :payload, :enriched_at, presence: true
  validates :api_url, :github_actor_id, uniqueness: true

  def avatar_stored?
    avatar_storage_key.present?
  end
end
