module WarpEngine
  module ActivityPub
    # Background job that turns a catalog change into fediverse activities
    # (WarpEngine::ActivityPub::CatalogService), so a publish never waits on key
    # generation or the follower lists. Queued by the engine on
    # <tt>warp_engine.publish</tt>, <tt>warp_engine.remove</tt> and
    # <tt>warp_engine.software_images</tt> while ActivityPub is on.
    class DispatchJob < ApplicationJob
      queue_as :default

      # The events it takes, each with the record class its id names.
      EVENTS = { "publish" => "WarpEngine::Catalog::Release", "remove_release" => "WarpEngine::Catalog::Release",
                 "remove_software" => "WarpEngine::Catalog::Software", "images" => "WarpEngine::Catalog::Software" }.freeze

      # Handles +event+ (a key of EVENTS) for the record +id+: posts a
      # published release, takes back a removed release or software, or
      # updates the actor of a software whose images changed.
      def perform(event, id)
        service = WarpEngine::ActivityPub::CatalogService.new
        case event
        when "publish" then (release = WarpEngine::Catalog::Release.kept.find_by(id: id)) && service.publish(release)
        when "remove_release" then (release = WarpEngine::Catalog::Release.find_by(id: id)) && service.remove(release)
        when "remove_software" then (software = WarpEngine::Catalog::Software.find_by(id: id)) && service.remove(software)
        when "images" then service.update_actor(id)
        end
      end
    end
  end
end
