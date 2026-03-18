class PushEventsController < ApplicationController
  def index
    @push_events = PushEvent.recent_first.limit(100)
  end

  def show
    @push_event = PushEvent.find_by!(github_event_id: params[:github_event_id])
  end
end
