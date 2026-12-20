require "bundler/setup"

APP_RAKEFILE = File.expand_path("spec/dummy/Rakefile", __dir__)
load "rails/tasks/engine.rake"

require "rspec/core/rake_task"
RSpec::Core::RakeTask.new(:spec)
task default: :spec

desc "Check the RBS signatures: sig/ alone as a host loads it, then Steep over app/ and lib/"
task :types do
  require "English"
  require "yaml"
  sh "bundle exec rbs collection install --frozen"
  sh "bundle exec rbs -I sig -I steep/stubs --collection rbs_collection.yaml validate"
  stdlib = YAML.load_file("sig/manifest.yaml").fetch("dependencies").map { |dependency| "-r #{dependency.fetch('name')}" }
  sh "bundle exec rbs -I sig #{stdlib.join(' ')} --collection rbs_collection.yaml validate"
  log = `bundle exec steep check 2>&1`
  puts log
  abort "steep crashed on a file (FATAL in its log), so that file was not checked" if log.include?("FATAL")
  abort "steep check failed" unless $CHILD_STATUS.success?
end

namespace :types do
  desc "Regenerate sig/rbs_rails (the models' columns, associations and scopes) from the test database (RAILS_ENV=test)"
  task models: "app:db:test:prepare" do
    require File.expand_path("spec/dummy/config/environment", __dir__)
    require "rbs_rails"
    Zeitwerk::Loader.eager_load_all
    FileUtils.rm_rf("sig/rbs_rails")
    ActiveRecord::Base.descendants.select { |model| model.name&.start_with?("WarpEngine::") && !model.abstract_class? }.each do |model|
      path = File.join("sig/rbs_rails", "#{model.name.underscore}.rbs")
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, RbsRails::ActiveRecord.class_to_rbs(model))
    end
  end
end
