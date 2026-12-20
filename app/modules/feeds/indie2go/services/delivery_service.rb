require "securerandom"

module WarpEngine
  module Feeds
    class Indie2go
      # Carries out one line of a partner store's delivery log
      # (WarpEngine::Feeds::FeedDelivery): a publish or an image change sends
      # the release under one +transaction_id+ (WarpEngine::Feeds::Indie2go::Client):
      # the metadata with every target's ZIP, the pictures, then each ZIP to
      # the upload address the metadata call answered for it; then keeps what is up
      # (WarpEngine::Feeds::FeedPublication) and the store link
      # (WarpEngine::Catalog::SoftwareLink of the feed's storefront); a removal
      # takes the link and the publication away.
      class DeliveryService
        # The most screenshots a send carries.
        MAX_SCREENSHOTS = 8

        # How long a send waits when the store is still checking the previous
        # update (+update_in_review+) before it tries again.
        REVIEW_WAIT = 10.minutes

        # How many attempts a line gets while the store is still checking the previous update.
        REVIEW_ATTEMPTS = 4

        # Carries out the line +line+ of +feed+ and finishes it: +succeeded+
        # with the partner's state, +skipped+ for a removal (the partner API
        # has none), +failed+ with the partner's answer, or with the error's
        # class and message when the send broke on our side. While the store
        # is still checking the previous update (+update_in_review+) the line
        # goes back to +queued+ and is sent again after REVIEW_WAIT, up to
        # REVIEW_ATTEMPTS attempts. Returns the line.
        def deliver(feed:, line:)
          line.update!(attempts: line.attempts + 1)
          case line.event
          when "remove_release", "remove_software" then unpublish(feed, line)
          else publish(feed, line)
          end
          log_delivery(feed, line)
        rescue Client::Failure => e
          return wait_for_review(feed, line, e) if e.code == "update_in_review" && line.attempts < REVIEW_ATTEMPTS

          line.update!(status: "failed", http_status: e.status, message: e.message.to_s[0, 512])
          log_delivery(feed, line)
        rescue StandardError => e
          Rails.logger.error("#{FeedLog.mark(Indie2go.type_name)} #{e.class}: #{e.message}\n#{Array(e.backtrace).first(10).join("\n")}")
          line.update!(status: "failed", message: "#{e.class}: #{e.message}"[0, 512])
          log_delivery(feed, line)
        end

        private

        def wait_for_review(feed, line, failure)
          line.update!(status: "queued", http_status: failure.status,
                       message: "the store is still checking the previous update; sent again in #{REVIEW_WAIT.inspect}")
          DeliveryJob.set(wait: REVIEW_WAIT).perform_later(feed.key, line.id)
          log_delivery(feed, line)
        end

        def log_delivery(feed, line)
          FeedLog.delivery(Indie2go.type_name, line, attempts: line.attempts, transaction_id: @transaction)
          line
        end

        def publish(feed, line)
          software_id = line.software_id #: Integer
          software = Catalog::SoftwareRepository.find_kept(software_id)
          release = release_of(feed, line, software)
          answer, state, targets = send_release(feed, software, release)
          remember(feed, software, release, answer.body, state)
          line.update!(status: "succeeded", http_status: answer.status, message: "#{release.version} sent (#{targets.join(', ')}), #{state || 'accepted'}")
        end

        def release_of(feed, line, software)
          release = line.release_id && Catalog::ReleaseRepository.find_kept_by_id(line.release_id)
          release ||= FeedPublicationRepository.find_for(feed.key, software.id)&.release
          release || feed.publishable_release(software) || raise(Client::Failure, "#{software.name} has no release to send")
        end

        def send_release(feed, software, release)
          composed = MetadataComposer.new(feed).compose(software, release)
          raise Client::Failure, "the metadata is incomplete: #{composed.problems.join('; ')}" unless composed.complete?

          transaction = @transaction = SecureRandom.uuid
          client = Client.new(feed)
          Artifact.new(feed, release).open do |zip|
            files = { "web" => zip }.merge(feed.desktop_files(release))
            check_sizes!(files)
            answer = client.metadata(metadata_body(feed, software, release, composed.data, transaction, files))
            send_images(feed, client, software, transaction)
            uploaded = upload_all(client, answer.body, files, transaction)
            [ answer, uploaded&.body&.dig("state") || answer.body["status"], files.keys ]
          end
        end

        def check_sizes!(files)
          files.each do |target, path|
            limit = Indie2go::MAX_BYTES.fetch(target)
            raise Client::Failure, "the #{target} ZIP is #{File.size(path)} bytes, the store takes at most #{limit}" if File.size(path) > limit
          end
        end

        def upload_all(client, body, files, transaction)
          entries = Array(body.dig("release", "artifacts")).index_by { |entry| entry["target"].to_s }
          files.map do |target, path|
            entry = entries[target] || raise(Client::Failure, "the store gave no upload address for #{target}")
            client.upload(entry, path, transaction)
          end.last
        end

        def metadata_body(feed, software, release, data, transaction, files)
          artifacts = files.map { |target, path| { "target" => target, "size" => File.size(path), "sha256" => Digest::SHA256.file(path).hexdigest } }
          data.merge("external_id" => software.name, "transaction_id" => transaction, "catalog_url" => feed.catalog_url(software),
                     "platforms" => files.keys,
                     "release" => { "version" => release.version, "changelog" => release.notes, "artifacts" => artifacts }.compact)
        end

        def send_images(feed, client, software, transaction)
          images = software.software_images.to_a
          cover = images.find(&:is_default?) || images.first
          send_image(feed, client, software, transaction, cover, kind: "cover") if cover
          (images - [ cover ]).first(MAX_SCREENSHOTS).each_with_index do |image, index|
            send_image(feed, client, software, transaction, image, kind: "screenshot", position: index + 1)
          end
        end

        def send_image(feed, client, software, transaction, image, kind:, position: nil)
          path = Catalog::Images.file_path_for(image.image_id)
          return if path.nil?

          params = { external_id: software.name, kind: kind, position: position, transaction_id: transaction }.compact
          Picture.open(path, min_size: feed.picture_min_size) { |file, content_type| client.image(params, file, content_type) }
        end

        def remember(feed, software, release, body, state)
          publication = FeedPublicationRepository.find_or_initialize_for(feed.key, software.id)
          publication.update!(release: release, version: release.version, remote_id: body["id"]&.to_s, remote_url: body["page_url"],
                              remote_status: state, published_at: Time.current)
          link_store(feed, software, body["page_url"]) if feed.storefront && body["page_url"].present?
        end

        def link_store(feed, software, url)
          link = Catalog::SoftwareLinkRepository.find_or_initialize_storefront(software_id: software.id, storefront: feed.storefront)
          label = link.label.presence || Catalog::Storefronts.find(feed.storefront)&.label || feed.storefront
          link.update!(url: url, label: label, deleted_at: nil)
        end

        def unpublish(feed, line)
          FeedPublicationRepository.find_for(feed.key, line.software_id)&.destroy!
          if feed.storefront
            software_id = line.software_id #: Integer
            Catalog::SoftwareLinkRepository.find_kept_storefront(software_id: software_id, storefront: feed.storefront)&.soft_delete!
          end
          line.update!(status: "skipped", message: "the partner API has no removal; the store link and the publication are gone here")
        end
      end
    end
  end
end
