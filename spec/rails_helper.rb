require "spec_helper"
ENV["RAILS_ENV"] ||= "test"
require_relative "dummy/config/environment"

abort("The Rails environment is running in production mode!") if Rails.env.production?
require "rspec/rails"
require_relative "support/tag_helpers"

begin
  ActiveRecord::Migration.maintain_test_schema!
rescue ActiveRecord::PendingMigrationError => e
  abort e.to_s.strip
end

FactoryBot.definition_file_paths = [ File.expand_path("factories", __dir__) ]
FactoryBot.reload

RSpec.configure do |config|
  config.use_transactional_fixtures = true
  { models: :model, requests: :request, jobs: :job, controllers: :controller }.each do |layer, type|
    config.define_derived_metadata(file_path: %r{/spec/modules/.+/#{layer}/}) do |metadata|
      metadata[:type] ||= type
    end
  end
  config.filter_rails_from_backtrace!

  config.include FactoryBot::Syntax::Methods
  config.before { WarpEngine::Current.reset }
  config.before { TagHelpers.reset! }
end

Shoulda::Matchers.configure do |config|
  config.integrate do |with|
    with.test_framework :rspec
    with.library :rails
  end
end
