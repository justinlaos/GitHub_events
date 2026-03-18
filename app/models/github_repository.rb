class GithubRepository < ApplicationRecord
  has_many :push_events, dependent: :nullify

  validates :full_name, :api_url, :payload, :enriched_at, presence: true
  validates :api_url, :repository_identifier, uniqueness: true
end
