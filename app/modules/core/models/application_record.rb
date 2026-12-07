module WarpEngine
  # Abstract base class of the engine's models.
  class ApplicationRecord < ActiveRecord::Base
    self.abstract_class = true

    # The names before the modules of the models whose name is not simply
    # their class name without its module: new class name => old name.
    MODEL_NAMES = {
      "WarpEngine::Feeds::ActivityPub::Actor" => "ApActor",
      "WarpEngine::Feeds::ActivityPub::BlockedDomain" => "ApBlockedDomain",
      "WarpEngine::Feeds::ActivityPub::Delivery" => "ApDelivery",
      "WarpEngine::Feeds::ActivityPub::Follower" => "ApFollower",
      "WarpEngine::Feeds::ActivityPub::Note" => "ApNote",
      "WarpEngine::Feeds::ActivityPub::Reaction" => "ApReaction",
      "WarpEngine::Feeds::ActivityPub::RemoteActor" => "ApRemoteActor",
      "WarpEngine::Feeds::ActivityPub::RemoteFollow" => "ApRemoteFollow",
      "WarpEngine::Feeds::ActivityPub::RemoteRelease" => "ApRemoteRelease",
      "WarpEngine::Ci::Repository" => "CiRepository",
      "WarpEngine::Clients::Config" => "ClientConfig",
      "WarpEngine::Local::ProviderState" => "LocalProvider",
      "WarpEngine::Local::Task" => "LocalTask",
      "WarpEngine::Feeds::Sync::Event" => "SyncEvent",
      "WarpEngine::Feeds::Sync::Peer" => "SyncPeer"
    }.freeze

    # Returns the model's ActiveModel::Name as it was before the modules
    # (WarpEngine::Ci::Repository answers as <tt>WarpEngine::CiRepository</tt>,
    # WarpEngine::Catalog::Software as <tt>WarpEngine::Software</tt>; see
    # MODEL_NAMES), so param keys (+ci_repository+), route keys, form ids and
    # i18n keys stay what hosts and forms already use.
    def self.model_name
      @_model_name ||= ActiveModel::Name.new(self, WarpEngine, "WarpEngine::#{MODEL_NAMES.fetch(name) { name.demodulize }}")
    end

    # Lets Ransack (the ActiveAdmin filters) search every column.
    def self.ransackable_attributes(auth_object = nil)
      column_names
    end

    # Lets Ransack (the ActiveAdmin filters) search through every association.
    def self.ransackable_associations(auth_object = nil)
      reflect_on_all_associations.map(&:name).map(&:to_s)
    end
  end
end
