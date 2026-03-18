namespace :ingest do
  desc "Run a single GitHub push-event ingestion pass"
  task run: :environment do
    run = Ingestion::Run.call
    if run.status == "skipped"
      puts "Ingestion skipped: #{run.message}."
    else
      puts "Ingestion completed with run ##{run.id} and #{run.records_processed} new push events."
    end
  end

  desc "Continuously ingest GitHub push events every INTERVAL seconds"
  task :poll, [:interval] => :environment do |_task, args|
    interval = (args[:interval] || ENV.fetch("INTERVAL", 60)).to_i

    Ingestion::Poller.new(interval: interval).call
  end
end
