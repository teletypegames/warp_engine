module WarpEngine
  module Catalog
    # One recorded download of a file: its +file_path+, the +release+ it
    # belongs to when known, the caller's IP address, user agent and referer,
    # and for a download through a feed the feed's key and the caller's
    # <tt>Client-Id</tt>. Soft-deletable.
    class Download < ApplicationRecord
      include SoftDeletable

      belongs_to :release, optional: true, class_name: "WarpEngine::Catalog::Release"

      validates :file_path, presence: true

      ActiveSupport.run_load_hooks(:warp_engine_download, self)
    end
  end
end
