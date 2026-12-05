module WarpEngine
  # Background job that turns a catalog change into fediverse activities
  # (WarpEngine::ActivityPubService), so a publish never waits on key
  # generation or the follower lists. Queued by the engine on
  # <tt>warp_engine.publish</tt>, <tt>warp_engine.remove</tt> and
  # <tt>warp_engine.software_images</tt> while ActivityPub is on.
  class ActivityPubDispatchJob < ApplicationJob
    queue_as :default

    # The events it takes, each with the record class its id names.
    EVENTS = { "publish" => "WarpEngine::Release", "remove_release" => "WarpEngine::Release",
               "remove_software" => "WarpEngine::Software", "images" => "WarpEngine::Software" }.freeze

    # Handles +event+ (a key of EVENTS) for the record +id+: posts a
    # published release, takes back a removed release or software, or
    # updates the actor of a software whose images changed.
    def perform(event, id)
      service = WarpEngine::ActivityPubService.new
      case event
      when "publish" then (release = WarpEngine::Release.kept.find_by(id: id)) && service.publish(release)
      when "remove_release" then (release = WarpEngine::Release.find_by(id: id)) && service.remove(release)
      when "remove_software" then (software = WarpEngine::Software.find_by(id: id)) && service.remove(software)
      when "images" then service.update_actor(id)
      end
    end
  end
end
