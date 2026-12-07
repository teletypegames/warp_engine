require "rails_helper"

RSpec.describe WarpEngine::ApplicationRecord do
  it "keeps the param keys and route keys of the names before the modules" do
    expect(WarpEngine::Ci::Repository.model_name).to have_attributes(param_key: "ci_repository", route_key: "ci_repositories")
    expect(WarpEngine::Feeds::Sync::Peer.model_name.param_key).to eq("sync_peer")
    expect(WarpEngine::Feeds::ActivityPub::Actor.model_name.param_key).to eq("ap_actor")
    expect(WarpEngine::Local::ProviderState.model_name.param_key).to eq("local_provider")
    expect(WarpEngine::Catalog::Software.model_name).to have_attributes(param_key: "software", i18n_key: :"warp_engine/software")
  end
end
