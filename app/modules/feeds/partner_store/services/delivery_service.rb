require "securerandom"

module WarpEngine
  module Feeds
    class PartnerStore
      # Carries out one line of a partner store's delivery log
      # (WarpEngine::Feeds::FeedDelivery): a publish or an image change sends
      # the release in three calls under one +transaction_id+
      # (WarpEngine::Feeds::PartnerStore::Client), then keeps what is up
      # (WarpEngine::Feeds::FeedPublication) and the store link
      # (WarpEngine::Catalog::SoftwareLink of the feed's storefront); a removal
      # takes the link and the publication away.
      class DeliveryService
        # The most screenshots a send carries.
        MAX_SCREENSHOTS = 8

        # Carries out the line +line+ of +feed+ and finishes it: +succeeded+
        # with the partner's status, +skipped+ for a removal (the partner API
        # has none), +failed+ with the partner's answer, or with the error's
        # class and message when the send broke on our side (the line never
        # stays +queued+). Returns the line.
        def deliver(feed:, line:)
          line.update!(attempts: line.attempts + 1)
          case line.event
          when "remove_release", "remove_software" then unpublish(feed, line)
          else publish(feed, line)
          end
          log_delivery(feed, line)
        rescue Client::Failure => e
          line.update!(status: "failed", http_status: e.status, message: e.message.to_s[0, 512])
          log_delivery(feed, line)
        rescue StandardError => e
          Rails.logger.error("#{CallLog::MARK} #{e.class}: #{e.message}\n#{Array(e.backtrace).first(10).join("\n")}")
          line.update!(status: "failed", message: "#{e.class}: #{e.message}"[0, 512])
          log_delivery(feed, line)
        end

        private

        def log_delivery(feed, line)
          CallLog.write("partner_delivery", feed: feed.key, delivery_id: line.id, delivery_event: line.event, subject: line.subject,
                                            software_id: line.software_id, status: line.status, http_status: line.http_status,
                                            message: line.message, attempts: line.attempts, transaction_id: @transaction)
          line
        end

        def publish(feed, line)
          software = Catalog::SoftwareRepository.find_kept(line.software_id)
          release = release_of(feed, line, software)
          answer = send_release(feed, software, release)
          remember(feed, software, release, answer.body)
          line.update!(status: "succeeded", http_status: answer.status, message: "#{release.version} sent, #{answer.body['status'] || 'accepted'}")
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
            answer = client.metadata(metadata_body(feed, software, release, composed.data, transaction, zip))
            send_images(feed, client, software, transaction)
            client.artifact({ external_id: software.name, version: release.version, transaction_id: transaction }, zip)
            answer
          end
        end

        def metadata_body(feed, software, release, data, transaction, zip)
          data.merge("external_id" => software.name, "transaction_id" => transaction, "catalog_url" => feed.catalog_url(software),
                     "release" => { "version" => release.version, "platform" => "web", "changelog" => release.notes,
                                    "size" => File.size(zip), "sha256" => Digest::SHA256.file(zip).hexdigest }.compact)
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

        def remember(feed, software, release, body)
          publication = FeedPublicationRepository.find_or_initialize_for(feed.key, software.id)
          publication.update!(release: release, version: release.version, remote_id: body["id"]&.to_s, remote_url: body["page_url"],
                              remote_status: body["status"], published_at: Time.current)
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
            Catalog::SoftwareLinkRepository.find_kept_storefront(software_id: line.software_id, storefront: feed.storefront)&.soft_delete!
          end
          line.update!(status: "skipped", message: "the partner API has no removal; the store link and the publication are gone here")
        end
      end
    end
  end
end
