module WarpEngine
  module Feeds
    class ActivityPub
      # Gives a record of the engine kept by HailingFrequencies (an Actor, a
      # Note) its own address, <tt>BASE/ap/KIND/N</tt> (see
      # HailingFrequencies::Actor), once it is created: +N+ is its id, unless
      # an address moved in from before holds that number; then one more than
      # the highest number and id in its table.
      module OwnAddress
        extend ActiveSupport::Concern

        included do
          after_create :take_address
        end

        class_methods do
          # The path segment of the addresses of the model (+actors+, +notes+).
          attr_accessor :address_kind

          # Returns the address of the model's record numbered +number+.
          def address_of(number) = "#{ActivityPub.base_url}/ap/#{address_kind}/#{number}"
        end

        private

        def take_address
          model = self.class.base_class
          number = id
          if model.unscoped.where.not(id: id).exists?(uri: self.class.address_of(number))
            prefix = self.class.address_of("")
            numbers = model.unscoped.where(model.arel_table[:uri].matches("#{prefix}%")).pluck(:uri).map { |uri| uri.delete_prefix(prefix).to_i }
            number = [ numbers.max.to_i, model.unscoped.maximum(:id).to_i ].max + 1
          end
          update_column(:uri, self.class.address_of(number))
        end
      end
    end
  end
end
