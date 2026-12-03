# Unfathomably native discovery cooldown tests
# File: native_discovery_cooldown_test.exs
# Purpose: Verify admission state survives search tasks without leaking or racing.
# Responsibilities: Cover origin isolation, expiry, concurrency, and bounded capacity.
# Does not contact external providers or change application configuration.

defmodule Pleroma.Web.ActivityPub.NativeDiscoveryCooldownTest do
  use ExUnit.Case, async: false

  alias Pleroma.Web.ActivityPub.NativeDiscoveryCooldown, as: Cooldown

  @key {Pleroma.HTTP.RemoteCooldown, :origins}
  @now ~U[2026-10-09 06:00:00Z]

  setup do
    before = :persistent_term.get(@key, :missing)
    :persistent_term.erase(@key)

    on_exit(fn ->
      if before == :missing,
        do: :persistent_term.erase(@key),
        else: :persistent_term.put(@key, before)
    end)

    :ok
  end

  test "shares a refusal across paths queries and default-port spellings" do
    assert :ok =
             Cooldown.record(
               "https://INDEX.example/api/v2/?q=one",
               [{"retry-after", "120"}],
               0,
               @now
             )

    assert Cooldown.remaining_seconds("https://index.example:443/api/v1/?q=two", 0) == 120
  end

  test "keeps different providers and ports independent" do
    Cooldown.record("https://index.example/", [{"retry-after", "120"}], 0, @now)
    assert Cooldown.remaining_seconds("https://other.example/", 0) == 0
    assert Cooldown.remaining_seconds("https://index.example:8443/", 0) == 0
  end

  test "does not shorten an existing refusal when a concurrent hint is shorter" do
    Cooldown.record("https://index.example/", [{"retry-after", "120"}], 0, @now)
    Cooldown.record("https://index.example/", [{"retry-after", "1"}], 1_000, @now)
    assert Cooldown.remaining_seconds("https://index.example/", 1_000) == 119
  end

  test "extends a refusal when a later hint requires more time" do
    Cooldown.record("https://index.example/", [{"retry-after", "1"}], 0, @now)
    Cooldown.record("https://index.example/", [{"retry-after", "120"}], 1_000, @now)
    assert Cooldown.remaining_seconds("https://index.example/", 1_000) == 120
  end

  test "allows the next request after expiry without a timer process" do
    now = System.monotonic_time(:millisecond)
    Cooldown.record("https://index.example/", [{"retry-after", "1"}], now - 2_000, @now)

    assert {:ok, %{status: 200}} =
             Cooldown.request("https://index.example/", fn -> {:ok, %{status: 200}} end)
  end

  test "retains refusal state after its search task exits" do
    task =
      Task.async(fn -> Cooldown.record("https://index.example/", [{"retry-after", "120"}]) end)

    assert Task.await(task) == :ok
    assert Cooldown.remaining_seconds("https://index.example/next") > 0
  end

  test "preserves all origins recorded by concurrent search tasks" do
    tasks =
      for number <- 1..16,
          do:
            Task.async(fn ->
              Cooldown.record(
                "https://index-#{number}.example/",
                [{"retry-after", "120"}],
                0,
                @now
              )
            end)

    assert Enum.all?(tasks, &(Task.await(&1, 15_000) == :ok))

    for number <- 1..16,
        do: assert(Cooldown.remaining_seconds("https://index-#{number}.example/", 0) == 120)
  end

  test "does not retain credentials or invalid origin keys" do
    for url <- [
          nil,
          %{},
          "relative",
          "https://",
          "https://user:secret@index.example/"
        ] do
      assert Cooldown.record(url, [], 0, @now) == :ignored
      assert Cooldown.remaining_seconds(url, 0) == 0
    end
  end

  test "handles the negative monotonic clock used by a running BEAM" do
    Cooldown.record("https://index.example/", [{"retry-after", "2"}], -1_000_000, @now)
    assert Cooldown.remaining_seconds("https://index.example/", -1_000_000) == 2
    assert Cooldown.remaining_seconds("https://index.example/", -998_000) == 0
  end

  test "preserves the full refusal response and skips a later callback" do
    url = "https://index.example/"

    response =
      {:ok, %{status: 429, headers: [{"retry-after", "120"}], body: "provider explanation"}}

    assert Cooldown.request(url, fn -> response end) == response

    assert Cooldown.request(url, fn -> flunk("paused provider was fetched") end) ==
             {:error, :provider_rate_limited}
  end

  test "does not treat ordinary errors or authentication refusals as rate limits" do
    for status <- [400, 401, 403, 404, 500, 503] do
      response = {:ok, %{status: status, headers: []}}
      assert Cooldown.request("https://index.example/", fn -> response end) == response
      assert Cooldown.remaining_seconds("https://index.example/") == 0
    end
  end

  test "does not let a late success clear a newer refusal" do
    parent = self()

    task =
      Task.async(fn ->
        Cooldown.request("https://index.example/", fn ->
          send(parent, {:started, self()})

          receive do
            :finish -> {:ok, %{status: 200}}
          end
        end)
      end)

    assert_receive {:started, requester}
    Cooldown.record("https://index.example/", [{"retry-after", "120"}])
    send(requester, :finish)
    assert Task.await(task) == {:ok, %{status: 200}}
    assert Cooldown.remaining_seconds("https://index.example/") > 0
  end

  test "bounds retained origins without evicting active refusals" do
    for number <- 1..128,
        do: Cooldown.record("https://index-#{number}.example/", [{"retry-after", "60"}], 0, @now)

    assert map_size(:persistent_term.get(@key)) == 128
    assert Cooldown.record("https://overflow.example/", [], 0, @now) == :full
    assert Cooldown.remaining_seconds("https://overflow.example/", 0) == 0
    assert Cooldown.remaining_seconds("https://healthy.example/", 0) == 0
    assert Cooldown.remaining_seconds("https://index-1.example/", 0) == 60
    assert Cooldown.remaining_seconds("https://overflow.example/", 60_000) == 0
    assert Cooldown.record("https://overflow.example/", [], 60_000, @now) == :ok
    assert map_size(:persistent_term.get(@key)) == 1
  end
end

# end of native_discovery_cooldown_test.exs
