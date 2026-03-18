namespace :enrich do
  desc "Process pending or deferred push-event enrichments"
  task pending: :environment do
    stats = Enrichment::ProcessPending.call
    puts "Enrichment backlog processed=#{stats[:processed]} deferred=#{stats[:deferred]} failed=#{stats[:failed]}."
  end

  desc "Backfill stored avatars for existing actors"
  task avatars: :environment do
    stats = ObjectStorage::BackfillActorAvatars.call
    puts "Avatar backfill processed=#{stats[:processed]} skipped=#{stats[:skipped]} failed=#{stats[:failed]}."
  end
end
