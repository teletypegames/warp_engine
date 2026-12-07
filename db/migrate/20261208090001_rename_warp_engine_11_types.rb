class RenameWarpEngine11Types < ActiveRecord::Migration[8.1]
  NAMES = {
    "WarpEngine::ActivityPub::Actor" => "WarpEngine::Feeds::ActivityPub::Actor",
    "WarpEngine::ActivityPub::BlockedDomain" => "WarpEngine::Feeds::ActivityPub::BlockedDomain",
    "WarpEngine::ActivityPub::Delivery" => "WarpEngine::Feeds::ActivityPub::Delivery",
    "WarpEngine::ActivityPub::Follower" => "WarpEngine::Feeds::ActivityPub::Follower",
    "WarpEngine::ActivityPub::Note" => "WarpEngine::Feeds::ActivityPub::Note",
    "WarpEngine::ActivityPub::Reaction" => "WarpEngine::Feeds::ActivityPub::Reaction",
    "WarpEngine::ActivityPub::RemoteActor" => "WarpEngine::Feeds::ActivityPub::RemoteActor",
    "WarpEngine::ActivityPub::RemoteFollow" => "WarpEngine::Feeds::ActivityPub::RemoteFollow",
    "WarpEngine::ActivityPub::RemoteRelease" => "WarpEngine::Feeds::ActivityPub::RemoteRelease",
    "WarpEngine::Forks::SoftwareFork" => "WarpEngine::Feeds::Forks::SoftwareFork",
    "WarpEngine::Sync::Event" => "WarpEngine::Feeds::Sync::Event",
    "WarpEngine::Sync::Peer" => "WarpEngine::Feeds::Sync::Peer"
  }.freeze

  COLUMNS = {
    application_tokens: :owner_type,
    softwares: :owner_type,
    device_grants: :subject_type,
    sync_peers: :created_by_type
  }.freeze

  def up = rewrite(NAMES)

  def down = rewrite(NAMES.invert)

  private

  def rewrite(names)
    COLUMNS.each do |table, column|
      next unless table_exists?(table) && column_exists?(table, column)

      names.each do |from, to|
        execute "UPDATE #{table} SET #{column} = #{connection.quote(to)} WHERE #{column} = #{connection.quote(from)}"
      end
    end
  end
end
