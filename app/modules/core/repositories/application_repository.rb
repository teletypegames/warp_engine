module WarpEngine
  # The base of the repositories, the one layer that reads and writes the
  # database: a repository per aggregate root (e.g. WarpEngine::Catalog::SoftwareRepository),
  # in its module's +repositories+ layer. Everything else asks a repository;
  # a model keeps its associations, validations, callbacks and the scopes the
  # repository builds on.
  #
  # A repository works on a +scope+, the model's whole table unless the
  # caller narrows it, and answers with records or relations through
  # methods named after what they find:
  #
  #   SoftwareRepository.new.find_kept_by_name!("impostor")
  #   SoftwareRepository.new(Software.where(owner: user)).listing(filters)
  #
  # Every public method is also callable on the class, on a repository over
  # the whole table (<tt>SoftwareRepository.find_kept_by_name!("impostor")</tt>).
  class ApplicationRepository
    class << self
      # Returns the model class the repository works on; a subclass defines it.
      def model
        raise NotImplementedError, "#{name} names no model"
      end

      # Forwards a public instance method called on the class to a repository
      # over the whole table.
      def method_missing(name, *args, **kwargs, &block)
        return super unless public_method_defined?(name)

        new.public_send(name, *args, **kwargs, &block)
      end

      # Answers +true+ for the public instance methods #method_missing forwards.
      def respond_to_missing?(name, include_private = false)
        public_method_defined?(name) || super
      end
    end

    # The relation the repository reads from and writes through.
    attr_reader :scope

    # Creates a repository over +scope+, the model's whole table by default.
    def initialize(scope = nil)
      @scope = scope || self.class.model.all
    end

    # Returns the record with +id+. Raises ActiveRecord::RecordNotFound.
    def find(id) = scope.find(id)

    # Returns the first record matching +attributes+, or +nil+.
    def find_by(**attributes) = scope.find_by(**attributes)

    # Returns the first record matching +attributes+. Raises
    # ActiveRecord::RecordNotFound.
    def find_by!(**attributes) = scope.find_by!(**attributes)

    # Returns +true+ when a record matches +attributes+.
    def exists?(**attributes) = scope.exists?(**attributes) # steep:ignore ArgumentTypeMismatch

    # Creates and returns a record. Raises ActiveRecord::RecordInvalid.
    def create!(**attributes, &block) = scope.create!(**attributes, &block)

    # Runs the block in a database transaction and returns its value.
    def transaction(&block) = self.class.model.transaction(&block)
  end
end
