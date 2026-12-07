require "rails_helper"

RSpec.describe WarpEngine::Feeds::ActivityPub::Content do
  it "renders a paragraph a line, leaving out the lines whose placeholder is empty" do
    html = described_class.render("%{title} is out.\n%{beta}\nPlay: %{play_url}\n", { title: "Ariadne <3", beta: "", play_url: "https://g.example/play" })

    expect(html).to eq('<p>Ariadne &lt;3 is out.</p><p>Play: <a href="https://g.example/play" rel="nofollow noopener" target="_blank">https://g.example/play</a></p>')
  end

  it "links the known hashtags" do
    html = described_class.render("%{hashtags}", { hashtags: "#c64 #other" }, tags: { "c64" => "https://g.example" })

    expect(html).to include('<a href="https://g.example" class="mention hashtag" rel="tag">#<span>c64</span></a>', "#other")
  end

  it "cuts a summary on a word" do
    expect(described_class.summary("one two three", 9)).to eq("one two…")
    expect(described_class.summary("short", 9)).to eq("short")
  end
end
