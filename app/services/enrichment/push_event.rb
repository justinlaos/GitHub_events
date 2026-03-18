module Enrichment
  class PushEvent
    def self.call(...)
      new(...).call
    end

    def self.missing_resource_urls(...)
      new(...).missing_resource_urls
    end

    def initialize(push_event:, event_payload:, resource_client:, binary_resource_client: Github::BinaryResourceClient.new, storage_client: ObjectStorage::Client.new)
      @push_event = push_event
      @event_payload = event_payload
      @resource_client = resource_client
      @binary_resource_client = binary_resource_client
      @storage_client = storage_client
    end

    def call
      actor = enrich_actor
      repository = enrich_repository

      push_event.update!(github_actor: actor, github_repository: repository)
      push_event.mark_enrichment_completed!
    end

    def missing_resource_urls
      [].tap do |urls|
        actor_url = resolved_actor_url
        repository_url = resolved_repository_url

        urls << actor_url if actor_url.present? && !GithubActor.exists?(api_url: actor_url)
        urls << repository_url if repository_url.present? && !GithubRepository.exists?(api_url: repository_url)
      end
    end

    private

    attr_reader :push_event, :event_payload, :resource_client, :binary_resource_client, :storage_client

    def enrich_actor
      api_url = resolved_actor_url
      actor = GithubActor.find_or_initialize_by(api_url: api_url)
      if actor.new_record? || actor.payload.blank?
        payload = resource_client.fetch_resource(api_url)
        actor.assign_attributes(
          github_actor_id: payload["id"],
          login: payload["login"],
          html_url: payload["html_url"],
          avatar_url: payload["avatar_url"],
          profile_type: payload["type"],
          payload: payload,
          enriched_at: Time.current
        )
        actor.save!
      end

      ObjectStorage::AvatarSync.call(actor: actor, binary_resource_client: binary_resource_client, storage_client: storage_client)
      actor
    end

    def enrich_repository
      api_url = resolved_repository_url
      repository = GithubRepository.find_or_initialize_by(api_url: api_url)
      return repository unless repository.new_record? || repository.payload.blank?

      payload = resource_client.fetch_resource(api_url)
      repository.assign_attributes(
        repository_identifier: payload["id"],
        full_name: payload["full_name"],
        html_url: payload["html_url"],
        description: payload["description"],
        private: payload["private"],
        fork: payload["fork"],
        language: payload["language"],
        stargazers_count: payload["stargazers_count"],
        forks_count: payload["forks_count"],
        watchers_count: payload["watchers_count"],
        open_issues_count: payload["open_issues_count"],
        default_branch: payload["default_branch"],
        payload: payload,
        enriched_at: Time.current
      )
      repository.save!
      repository
    end

    def resolved_actor_url
      push_event.actor_api_url || event_payload.dig("actor", "url")
    end

    def resolved_repository_url
      push_event.repository_api_url || event_payload.dig("repo", "url")
    end
  end
end
