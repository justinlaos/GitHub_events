# GitHub Events

Rails 8 application with PostgreSQL and a Docker Compose workflow.

## Design brief

The problem here is straightforward: pull public GitHub push activity into a local system, keep the original event data, add enough structure and enrichment to make it useful later, and make sure it behaves sensibly when GitHub or the network is noisy.

I kept the architecture pretty small. Rails handles the app and UI, PostgreSQL is the system of record, ingestion can run once or in a poll loop, and enrichment follows the actor and repo URLs already present in the event payload. Raw JSON stays stored, and the important push fields are also copied into normal columns so queries do not have to dig through JSON.

The main tradeoff is that I chose predictable behavior over maximum throughput. The app de-duplicates by GitHub event id, uses a lease to avoid overlapping runs, and defers enrichment when rate limits or fan-out limits make that safer. On failures, it retries the GitHub calls that should be retried and keeps the push event even if enrichment has to wait.

What I did not build: a background job system, long-term retention management for stored push events, or a reporting layer. The app does prune old ingestion-run metadata, but it does not automatically expire the core analytical event history.

## Start the system

```bash
docker compose up --build
```

The app is available at http://127.0.0.1:3000.

## Run ingestion

```bash
docker compose run --rm ingest
```

The ingester reads the GitHub Public Events API and persists only `PushEvent` records.
For deterministic local runs, provide a JSON file containing the same event-array shape:

```bash
GITHUB_EVENTS_SOURCE_FILE=/rails/test/fixtures/files/github_events.json docker compose run --rm ingest
```

To poll continuously instead of running a single pass:

```bash
docker compose run --rm ingest bin/rake "ingest:poll[60]"
```

To process pending or deferred enrichments separately:

```bash
docker compose run --rm ingest bin/rake enrich:pending
```

Stored events can be inspected in the app UI at `/push_events` and `/push_events/:github_event_id`.

Push event enrichment uses the actor and repository URLs carried in each event. Live events use GitHub API URLs; deterministic fixtures can use `fixture://...` URLs that resolve to local JSON files under `test/fixtures/github_api`.
Inline enrichment can be disabled with `ENRICH_INLINE=0`, and per-run inline fan-out is capped with `ENRICHMENT_FAN_OUT_LIMIT`.
Ingestion is protected by a PostgreSQL advisory lock so overlapping restarts skip cleanly instead of double-processing the feed.
Old `ingestion_runs` metadata is pruned automatically; configure the retained history window with `INGESTION_RUN_RETENTION_COUNT`.
Contributor avatars are cached in the configured Rails storage service, with durable object references stored on `github_actors`. Re-downloads are skipped when the source URL is unchanged, and old avatar objects are deleted when a newer source replaces them.

## How to verify it's working

1. Start the app:

```bash
docker compose up --build
```

2. In a second terminal, run ingestion. For a predictable check, use the fixture:

```bash
GITHUB_EVENTS_SOURCE_FILE=/rails/test/fixtures/files/github_events.json docker compose run --rm ingest
```

3. Watch the logs:

```bash
docker compose logs -f
```

You should see lines like:
- `[ingest] starting`
- `[ingest] fetched total_events=...`
- `[ingest] processed event_id=...`
- `[ingest] summary processed=...`

If GitHub is unhappy, you should see retries, deferrals, or poll failures rather than a crash loop.

4. Check the UI:

- [http://127.0.0.1:3000/push_events](http://127.0.0.1:3000/push_events)
- [http://127.0.0.1:3000/push_events/3001](http://127.0.0.1:3000/push_events/3001)

5. If you want to check PostgreSQL directly, these are the main tables:

```bash
docker compose exec db psql -U postgres -d github_events_development -c "select github_event_id, repository_name, enrichment_status from push_events order by id desc limit 5;"
docker compose exec db psql -U postgres -d github_events_development -c "select login, avatar_storage_key from github_actors order by id desc limit 5;"
docker compose exec db psql -U postgres -d github_events_development -c "select full_name from github_repositories order by id desc limit 5;"
docker compose exec db psql -U postgres -d github_events_development -c "select status, records_processed, source from ingestion_runs order by id desc limit 5;"
```

For the fixture run, results should appear within a few seconds of the command finishing. For live polling, you should usually see results on the first pass, then more as each poll interval completes.

## Data model

Each stored `push_events` row keeps two representations of the same GitHub `PushEvent`:

- `payload` stores the raw event JSON unchanged for audit/debug use.
- Structured columns store the fields the app needs to query directly without JSON parsing: `repository_identifier` (GitHub `payload.repository_id`), `push_identifier` (`payload.push_id`), `push_ref` (`payload.ref`), `head_sha` (`payload.head`), and `before_sha` (`payload.before`).

This split keeps ingestion lossless while making common analyst queries indexable in PostgreSQL.

## Run tests

```bash
docker compose run --rm test
```

The suite currently uses two complementary layers:

- Unit and service tests for ingestion, enrichment, retries, fan-out limits, idempotency, cleanup, and object-storage behavior.
- Integration tests for the deterministic fixture-backed ingest-to-UI flow, which verifies that a stored push event can be inspected through the Rails pages without live network dependencies.
