require "rails_helper"

RSpec.describe "WarpEngine publish hooks" do
  include ActiveJob::TestHelper

  let(:software) { create(:software, status: "released") }
  let(:release) { create(:release, software: software, version: "1.0.0") }

  before { allow(WarpEngine::Feeds).to receive(:dispatch) }

  def publish
    ActiveSupport::Notifications.instrument("warp_engine.publish", release: release, software: software,
                                                                   platform: software.platform, source: :ci)
  end

  it "publishes a software without a source repository quietly" do
    allow(Rails.logger).to receive(:error)

    publish

    expect(Rails.logger).not_to have_received(:error).with(/after publish/)
    expect(enqueued_jobs.map { |job| job["job_class"] }).not_to include("WarpEngine::Catalog::SourceVerifyJob")
  end

  it "verifies a source repository nobody has checked yet" do
    software.create_source!(url: "https://git.example.org/games/pong")

    expect { publish }.to have_enqueued_job(WarpEngine::Catalog::SourceVerifyJob).with(software.source.id)
  end
end
