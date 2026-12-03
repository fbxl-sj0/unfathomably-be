# Unfathomably remote emoji qualification
# File: steal_emoji_worker_test.exs
# Purpose: Exercise late filesystem writers and invalid queued media inputs.
# Owns isolated test files and mocked HTTP, not live emoji or federation data.

defmodule Pleroma.Workers.StealEmojiWorkerTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Workers.StealEmojiWorker

  @shortcode "uf_atomic_test"
  @url "https://cdn.example/emoji/atomic.png"

  setup do
    path =
      Path.join(System.tmp_dir!(), "uf-emoji-053-#{Base.encode16(:crypto.strong_rand_bytes(8))}")

    File.mkdir_p!(path)

    clear_config_section(:mrf_steal_emoji,
      hosts: ["actor.example"],
      rejected_shortcodes: [],
      path: path,
      size_limit: 284_468
    )

    clear_config([:media_proxy, :enabled], false)
    on_exit(fn -> File.rm_rf!(path) end)
    %{path: path}
  end

  test "preserves a working image installed while its download was in flight", %{path: path} do
    target = Path.join(path, @shortcode <> ".png")
    working = File.read!("test/instance_static/emoji/test_pack/blank.png")
    replacement = File.read!("test/fixtures/image.jpg")

    Tesla.Mock.mock(fn %{method: :get, url: @url} ->
      File.write!(target, working)
      %Tesla.Env{status: 200, body: replacement}
    end)

    assert :ok = StealEmojiWorker.perform(job())
    assert File.read!(target) == working
    assert File.ls!(path) == [@shortcode <> ".png"]
  end

  test "keeps a late winner with a different image extension", %{path: path} do
    target = Path.join(path, @shortcode <> ".jpg")
    working = File.read!("test/fixtures/image.jpg")

    Tesla.Mock.mock(fn %{method: :get, url: @url} ->
      File.write!(target, working)
      %Tesla.Env{status: 200, body: "replacement"}
    end)

    assert :ok = StealEmojiWorker.perform(job())
    assert File.read!(target) == working
    assert File.ls!(path) == [@shortcode <> ".jpg"]
  end

  test "does not refetch an already installed shortcode", %{path: path} do
    File.write!(Path.join(path, @shortcode <> ".png"), "working")
    Tesla.Mock.mock(fn _env -> flunk("existing emoji must not be refetched") end)

    assert :ok = StealEmojiWorker.perform(job())
  end

  test "still installs an allowed actor's emoji hosted on a separate CDN", %{path: path} do
    body = File.read!("test/instance_static/emoji/test_pack/blank.png")
    Tesla.Mock.mock(fn %{method: :get, url: @url} -> %Tesla.Env{status: 200, body: body} end)

    assert :ok = StealEmojiWorker.perform(job())
    assert File.read!(Path.join(path, @shortcode <> ".png")) == body
    assert File.ls!(path) == [@shortcode <> ".png"]
  end

  test "does not adopt the CDN hostname as the admission identity", %{path: path} do
    Tesla.Mock.mock(fn _env -> flunk("an unapproved actor's emoji must not be fetched") end)

    assert :discard = StealEmojiWorker.perform(job(@url, "cdn.example"))
    assert File.ls!(path) == []
  end

  test "discards an empty successful response instead of permanently installing it", %{path: path} do
    Tesla.Mock.mock(fn %{method: :get, url: @url} -> %Tesla.Env{status: 200, body: ""} end)

    assert :discard = StealEmojiWorker.perform(job())
    assert File.ls!(path) == []
  end

  test "keeps transient server failures retryable without creating media", %{path: path} do
    Tesla.Mock.mock(fn %{method: :get, url: @url} ->
      %Tesla.Env{status: 502, body: "unavailable"}
    end)

    assert {:error, {:http_status, 502}} = StealEmojiWorker.perform(job())
    assert File.ls!(path) == []
  end

  test "retains the install-time body-size guard", %{path: path} do
    clear_config([:mrf_steal_emoji, :size_limit], 4)
    Tesla.Mock.mock(fn %{method: :get, url: @url} -> %Tesla.Env{status: 200, body: "12345"} end)

    assert :discard = StealEmojiWorker.perform(job())
    assert File.ls!(path) == []
  end

  for {label, value} <- [
        {"nil", nil},
        {"boolean", false},
        {"integer", 42},
        {"map", %{}},
        {"list", []},
        {"invalid UTF-8", <<255>>},
        {"empty", ""}
      ] do
    @invalid_url value
    test "discards a queued #{label} URL without fetching", %{path: path} do
      Tesla.Mock.mock(fn _env -> flunk("invalid queued URLs must not reach HTTP") end)

      assert :discard = StealEmojiWorker.perform(job(@invalid_url))
      assert File.ls!(path) == []
    end
  end

  defp job(url \\ @url, source_host \\ "actor.example") do
    %Oban.Job{args: %{"shortcode" => @shortcode, "url" => url, "source_host" => source_host}}
  end
end

# end of steal_emoji_worker_test.exs
