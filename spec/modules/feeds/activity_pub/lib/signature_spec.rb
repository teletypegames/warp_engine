require "rails_helper"

RSpec.describe WarpEngine::Feeds::ActivityPub::Signature do
  let(:key) { OpenSSL::PKey::RSA.generate(2048) }
  let(:body) { '{"type":"Follow"}' }
  let(:url) { "https://games.example/ap/inbox" }
  let(:signed) { described_class.sign(method: "POST", url: url, body: body, key_id: "https://a.example/u#main-key", private_key: key.to_pem) }

  def verify(headers: signed.transform_keys(&:downcase), sent_body: body, now: Time.now.utc)
    described_class.verify!(method: "POST", path: "/ap/inbox", headers: headers, body: sent_body,
                            parsed: described_class.parse(signed["Signature"]), public_key: key.public_key.to_pem, now: now)
  end

  it "signs a request the way it checks one" do
    expect(signed["Signature"]).to include('keyId="https://a.example/u#main-key"', 'algorithm="rsa-sha256"',
                                           'headers="(request-target) host date digest"')
    expect(verify).to be(true)
  end

  it "refuses a changed body" do
    expect { verify(sent_body: '{"type":"Undo"}') }.to raise_error(described_class::Invalid, /digest/)
  end

  it "refuses a stale date" do
    expect { verify(now: 1.hour.from_now.utc) }.to raise_error(described_class::Invalid, /Date/)
  end

  it "refuses another key" do
    other = OpenSSL::PKey::RSA.generate(2048)
    expect do
      described_class.verify!(method: "POST", path: "/ap/inbox", headers: signed.transform_keys(&:downcase), body: body,
                              parsed: described_class.parse(signed["Signature"]), public_key: other.public_key.to_pem)
    end.to raise_error(described_class::Invalid, /does not match/)
  end

  it "reads hs2019 and refuses an unknown algorithm" do
    expect(described_class.parse('keyId="k",algorithm="hs2019",headers="date",signature="YQ=="').algorithm).to eq("hs2019")
    expect { described_class.parse('keyId="k",algorithm="ed25519",signature="YQ=="') }.to raise_error(described_class::Invalid)
  end
end
