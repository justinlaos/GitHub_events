class GithubActorsController < ApplicationController
  def avatar
    actor = GithubActor.find(params[:id])
    head :not_found and return unless actor.avatar_stored?

    data = ObjectStorage::Client.new.download(actor.avatar_storage_key)
    send_data data, type: actor.avatar_content_type, disposition: "inline"
  end
end
