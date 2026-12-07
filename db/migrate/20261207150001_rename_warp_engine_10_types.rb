# WarpEngine 10.0 moved the models into module namespaces
# (WarpEngine::SyncPeer became WarpEngine::Sync::Peer, ...). The polymorphic
# +_type+ columns that can hold an engine model's class name are rewritten to
# the new names, and back on rollback.
class RenameWarpEngine10Types < ActiveRecord::Migration[8.1]
  NAMES = {
    "WarpEngine::ApActor" => "WarpEngine::ActivityPub::Actor",
    "WarpEngine::ApBlockedDomain" => "WarpEngine::ActivityPub::BlockedDomain",
    "WarpEngine::ApDelivery" => "WarpEngine::ActivityPub::Delivery",
    "WarpEngine::ApFollower" => "WarpEngine::ActivityPub::Follower",
    "WarpEngine::ApNote" => "WarpEngine::ActivityPub::Note",
    "WarpEngine::ApReaction" => "WarpEngine::ActivityPub::Reaction",
    "WarpEngine::ApRemoteActor" => "WarpEngine::ActivityPub::RemoteActor",
    "WarpEngine::ApRemoteFollow" => "WarpEngine::ActivityPub::RemoteFollow",
    "WarpEngine::ApRemoteRelease" => "WarpEngine::ActivityPub::RemoteRelease",
    "WarpEngine::ApplicationToken" => "WarpEngine::Access::ApplicationToken",
    "WarpEngine::CiRepository" => "WarpEngine::Ci::Repository",
    "WarpEngine::ClientConfig" => "WarpEngine::Clients::Config",
    "WarpEngine::DeviceGrant" => "WarpEngine::Access::DeviceGrant",
    "WarpEngine::Download" => "WarpEngine::Catalog::Download",
    "WarpEngine::FeedDelivery" => "WarpEngine::Feeds::FeedDelivery",
    "WarpEngine::LocalProvider" => "WarpEngine::Local::ProviderState",
    "WarpEngine::LocalTask" => "WarpEngine::Local::Task",
    "WarpEngine::PlatformLink" => "WarpEngine::Catalog::PlatformLink",
    "WarpEngine::ReleaseAsset" => "WarpEngine::Catalog::ReleaseAsset",
    "WarpEngine::Release" => "WarpEngine::Catalog::Release",
    "WarpEngine::RuntimeComponent" => "WarpEngine::Platform::RuntimeComponent",
    "WarpEngine::RuntimeVersion" => "WarpEngine::Platform::RuntimeVersion",
    "WarpEngine::SoftwareCategory" => "WarpEngine::Catalog::SoftwareCategory",
    "WarpEngine::SoftwareFork" => "WarpEngine::Forks::SoftwareFork",
    "WarpEngine::SoftwareImage" => "WarpEngine::Catalog::SoftwareImage",
    "WarpEngine::SoftwareLink" => "WarpEngine::Catalog::SoftwareLink",
    "WarpEngine::SoftwareSource" => "WarpEngine::Catalog::SoftwareSource",
    "WarpEngine::SoftwareStatus" => "WarpEngine::Catalog::SoftwareStatus",
    "WarpEngine::Software" => "WarpEngine::Catalog::Software",
    "WarpEngine::SyncEvent" => "WarpEngine::Sync::Event",
    "WarpEngine::SyncPeer" => "WarpEngine::Sync::Peer"
  }.freeze

  COLUMNS = {
    application_tokens: :owner_type,
    softwares: :owner_type,
    device_grants: :subject_type,
    sync_peers: :created_by_type
  }.freeze

  def up
    rewrite(NAMES)
  end

  def down
    rewrite(NAMES.invert)
  end

  private

  def rewrite(names)
    COLUMNS.each do |table, column|
      next unless table_exists?(table) && column_exists?(table, column)

      names.each do |from, to|
        execute "UPDATE #{table} SET #{column} = #{quote(to)} WHERE #{column} = #{quote(from)}"
      end
    end
  end

  def quote(value) = connection.quote(value)
end
