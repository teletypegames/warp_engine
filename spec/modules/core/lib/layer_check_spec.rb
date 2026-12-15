require "rails_helper"

RSpec.describe WarpEngine::LayerCheck do
  subject(:check) { described_class.new }

  it "finds no folder that is not a layer" do
    expect(check.problems.select { |problem| problem.rule == :layers }.map(&:to_s)).to eq([])
  end

  it "finds no model query outside the models and the repositories" do
    expect(check.problems.select { |problem| problem.rule == :queries }.map(&:to_s)).to eq([])
  end

  it "finds no module referring to a module it may not" do
    expect(check.problems.select { |problem| problem.rule == :modules }.map(&:to_s)).to eq([])
  end

  it "reports a model query in a service or a rake task, a stray folder and a forbidden module reference" do
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(File.join(dir, "lib/tasks"))
      File.write(File.join(dir, "lib/tasks/forks.rake"), <<~RUBY)
        task :forks do
          WarpEngine::Forks::Fork.where(open: true).each { |fork| puts WarpEngine::Local::Task.model_name }
          WarpEngine::Forks::Fork.new
        end
      RUBY
      FileUtils.mkdir_p(File.join(dir, "app/modules/forks/services"))
      FileUtils.mkdir_p(File.join(dir, "app/modules/forks/models"))
      FileUtils.mkdir_p(File.join(dir, "app/modules/forks/presenters"))
      FileUtils.mkdir_p(File.join(dir, "app/modules/local/models"))
      File.write(File.join(dir, "app/modules/forks/models/fork.rb"), "module WarpEngine\n  module Forks\n    class Fork < ApplicationRecord\n    end\n  end\nend\n")
      File.write(File.join(dir, "app/modules/forks/services/fork_service.rb"), <<~RUBY)
        module WarpEngine
          module Forks
            class ForkService
              def all = Fork.where(open: true)
              def build = Fork.new
              def other = WarpEngine::Local::Task
            end
          end
        end
      RUBY

      messages = described_class.new(File.join(dir, "app/modules")).problems.map(&:to_s)

      expect(messages).to contain_exactly(
        "app/modules/forks/presenters: [layers] presenters is no layer",
        "app/modules/forks/services/fork_service.rb: [queries] Forks::Fork.where outside a repository",
        "app/modules/forks/services/fork_service.rb: [modules] forks refers to local",
        "lib/tasks/forks.rake: [queries] Forks::Fork.where outside a repository"
      )
    end
  end
end
