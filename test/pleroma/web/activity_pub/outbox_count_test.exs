# Unfathomably ActivityPub outbox count regression tests
# File: outbox_count_test.exs
# Purpose: Preserve count visibility while bounding failure and page work.
# Responsibilities: Audience parity, resource exclusions and loader failures.
# This suite does not contact peers, run migrations or publish production data.

defmodule Pleroma.Web.ActivityPub.OutboxCountTest do
  use Pleroma.Web.ConnCase

  import Mock
  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.ActivityPub.NativeObject
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.Endpoint

  require Pleroma.Constants

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    clear_config([:instance, :federating], true)
    :ok
  end

  defp legacy_total(author, reader, opts) do
    author
    |> ActivityPub.fetch_user_activities(reader, Map.merge(opts, %{total: true, limit: 1}))
    |> Keyword.fetch!(:total)
  end

  defp assert_parity(author, reader, opts \\ %{}) do
    expected = legacy_total(author, reader, opts)
    assert ActivityPub.count_user_activities(author, reader, opts) == expected

    if author.local and is_nil(reader) do
      assert ActivityPub.count_user_activities(%{author | note_count: 8_192}, nil, opts) ==
               expected
    end

    expected
  end

  @doc false
  def observe_query(_event, _measurements, metadata, {owner, reference}) do
    if self() == owner and is_binary(metadata.query) do
      send(owner, {:outbox_count_query, reference, metadata.query})
    end
  end

  defp capture_queries(function) do
    reference = make_ref()
    handler = {__MODULE__, reference}
    event = (Repo.config()[:telemetry_prefix] || [:pleroma, :repo]) ++ [:query]
    :ok = :telemetry.attach(handler, event, &__MODULE__.observe_query/4, {self(), reference})

    try do
      result = function.()
      {result, collect_queries(reference, [])}
    after
      :telemetry.detach(handler)
    end
  end

  defp collect_queries(reference, queries) do
    receive do
      {:outbox_count_query, ^reference, query} -> collect_queries(reference, [query | queries])
    after
      0 -> Enum.reverse(queries)
    end
  end

  test "count-only lookup executes no discarded activity page" do
    author = insert(:user)
    assert {:ok, _activity} = CommonAPI.post(author, %{status: "Public status"})

    {total, queries} = capture_queries(fn -> ActivityPub.count_user_activities(author, nil) end)
    assert total == 1
    assert [query] = Enum.filter(queries, &String.contains?(&1, "activities"))
    assert String.starts_with?(query, "SELECT count(")
    assert query =~ "CASE jsonb_typeof"
    refute query =~ "associated_object_id("
  end

  test "outbox count plans with the current actor and audience values" do
    author = insert(:user)

    with_mock Repo, [:passthrough],
      aggregate: fn _query, :count, :id, options ->
        assert Keyword.fetch!(options, :prepare) == :unnamed
        assert Keyword.fetch!(options, :timeout) == 10_000
        assert Keyword.fetch!(options, :mode) == :savepoint
        42
      end do
      assert ActivityPub.count_user_activities(author, nil) == 42
    end
  end

  test "a large local anonymous outbox preserves the same visibility in cursor mode" do
    author = insert(:user, note_count: 8_192)
    recipient = insert(:user)
    assert {:ok, _} = CommonAPI.post(author, %{status: "Visible to anyone"})

    assert {:ok, _} =
             CommonAPI.post(author, %{
               status: "@#{recipient.nickname} Private note",
               visibility: "direct"
             })

    {total, queries} = capture_queries(fn -> ActivityPub.count_user_activities(author, nil) end)
    assert total == 1
    assert Enum.any?(queries, &String.starts_with?(&1, "DECLARE outbox_count_cursor NO SCROLL"))
    assert Enum.any?(queries, &String.starts_with?(&1, "MOVE FORWARD"))
    assert ActivityPub.count_user_activities(%{author | note_count: 0}, nil) == total
    assert assert_parity(author, recipient) == 2
  end

  test "anonymous, owner, recipient and unrelated readers retain their audiences" do
    author = insert(:user)
    recipient = insert(:user)
    unrelated = insert(:user)
    assert {:ok, _public} = CommonAPI.post(author, %{status: "Public status"})

    assert {:ok, _private} =
             CommonAPI.post(author, %{
               status: "@#{recipient.nickname} A direct status",
               visibility: "direct"
             })

    assert assert_parity(author, nil) == 1
    assert assert_parity(author, unrelated) == 1
    assert assert_parity(author, author) == 2
    assert assert_parity(author, recipient) == 2
  end

  test "public boosts count without substituting the public note counter" do
    author = insert(:user)
    other = insert(:user)
    assert {:ok, target} = CommonAPI.post(other, %{status: "A public target"})
    assert {:ok, _boost} = CommonAPI.repeat(target.id, author)
    assert assert_parity(author, nil, %{include_poll_votes: true}) == 1
  end

  test "outbox counts resolve both stored objects and first entries in legacy arrays" do
    author = insert(:user)
    public = Pleroma.Constants.as_public()
    {:ok, post} = CommonAPI.post(author, %{status: "Referenced post"})
    id = post.data["object"]

    elem_refs = [
      %{"id" => id},
      [id, %{"id" => "ignored"}],
      [%{"id" => id}, false],
      [nil, id],
      %{"id" => 123},
      [[id]],
      []
    ]

    for object <- elem_refs do
      Repo.insert!(%Activity{
        actor: author.ap_id,
        local: true,
        recipients: [public],
        data: %{
          "id" => Endpoint.url() <> "/activities/" <> Ecto.UUID.generate(),
          "type" => "Create",
          "actor" => author.ap_id,
          "object" => object,
          "to" => [public]
        }
      })
    end

    assert assert_parity(author, nil, %{include_poll_votes: true}) == 4
  end

  test "catalogue resources remain absent from ordinary outbox totals" do
    author = insert(:user)
    assert {:ok, _post} = CommonAPI.post(author, %{status: "Ordinary public status"})

    assert {:ok, _work} =
             NativeObject.create(author, %{
               template: "book_work",
               title: "A catalogue work",
               content: "Bibliography, not a review",
               fields: %{}
             })

    assert assert_parity(author, nil, %{include_poll_votes: true}) == 1
  end

  test "poll answers preserve the explicit include-poll-votes option" do
    author = insert(:user)
    public = Pleroma.Constants.as_public()
    object_id = Endpoint.url() <> "/objects/" <> Ecto.UUID.generate()

    Repo.insert!(%Object{
      data: %{
        "id" => object_id,
        "type" => "Answer",
        "actor" => author.ap_id,
        "to" => [public],
        "cc" => [],
        "name" => "An answer",
        "inReplyTo" => Endpoint.url() <> "/objects/" <> Ecto.UUID.generate(),
        "content" => "An answer"
      }
    })

    Repo.insert!(%Activity{
      actor: author.ap_id,
      local: true,
      recipients: [public],
      data: %{
        "id" => Endpoint.url() <> "/activities/" <> Ecto.UUID.generate(),
        "type" => "Create",
        "actor" => author.ap_id,
        "object" => object_id,
        "to" => [public],
        "cc" => []
      }
    })

    assert assert_parity(author, nil) == 0
    assert assert_parity(author, nil, %{include_poll_votes: true}) == 1
  end

  test "current database actor activation still controls the count" do
    author = insert(:user)
    assert {:ok, _post} = CommonAPI.post(author, %{status: "Public status"})
    Repo.update!(Ecto.Changeset.change(author, is_active: false))
    assert assert_parity(author, nil) == 0
  end

  test "muted-reader count stays equal to the normal activity query" do
    author = insert(:user)
    reader = insert(:user)
    assert {:ok, _post} = CommonAPI.post(author, %{status: "Public status"})
    assert elem(User.mute(reader, author), 0) == :ok
    assert assert_parity(author, reader) == 0
  end

  test "loader exceptions preserve navigation without running another count", %{conn: conn} do
    author = insert(:user)
    User.set_cache(author)

    Mox.stub(Pleroma.CachexMock, :fetch, fn
      :web_resp_cache, {:activity_pub_outbox_total, _, _}, _loader ->
        {:error, %Cachex.Error{message: "Count loader failed", stack: []}}

      cache, key, loader ->
        Pleroma.CachexProxy.fetch(cache, key, loader)
    end)

    {conn, queries} = capture_queries(fn -> get(conn, "/users/#{author.nickname}/outbox") end)
    assert conn.status == 200
    body = Jason.decode!(response(conn, 200))
    assert body["first"] == author.ap_id <> "/outbox?page=true"
    refute Map.has_key?(body, "totalItems")
    refute Enum.any?(queries, &String.starts_with?(&1, "SELECT count("))
  end

  test "cache absence retains the count-only fallback", %{conn: conn} do
    author = insert(:user)
    assert {:ok, _post} = CommonAPI.post(author, %{status: "Public status"})
    User.set_cache(author)

    Mox.stub(Pleroma.CachexMock, :fetch, fn
      :web_resp_cache, {:activity_pub_outbox_total, _, _}, _loader ->
        {:error, :no_cache}

      cache, key, loader ->
        Pleroma.CachexProxy.fetch(cache, key, loader)
    end)

    conn = get(conn, "/users/#{author.nickname}/outbox")
    assert Jason.decode!(response(conn, 200))["totalItems"] == 1
  end

  test "calculation failures are briefly cached instead of repeated", %{conn: conn} do
    author = insert(:user)
    User.set_cache(author)

    with_mock ActivityPub, [:passthrough],
      count_user_activities: fn _author, _reader, _opts ->
        raise DBConnection.ConnectionError, message: "Simulated count failure"
      end do
      first = get(conn, "/users/#{author.nickname}/outbox")
      second = conn |> recycle() |> get("/users/#{author.nickname}/outbox")
      assert first.status == 200
      assert second.status == 200
      refute Map.has_key?(Jason.decode!(response(first, 200)), "totalItems")
      refute Map.has_key?(Jason.decode!(response(second, 200)), "totalItems")
      assert :meck.num_calls(ActivityPub, :count_user_activities, [:_, :_, :_]) == 1

      key = {:activity_pub_outbox_total, author.id, nil}
      assert Cachex.get(:web_resp_cache, key) == {:ok, {:error, :outbox_total_unavailable}}
      assert {:ok, ttl} = Cachex.ttl(:web_resp_cache, key)
      assert ttl > 0 and ttl <= 60_000
    end
  end

  test "worker exit results never trigger an uncached recount", %{conn: conn} do
    author = insert(:user)
    User.set_cache(author)

    for reason <- [:killed, {:timeout, {GenServer, :call, []}}] do
      Mox.stub(Pleroma.CachexMock, :fetch, fn
        :web_resp_cache, {:activity_pub_outbox_total, _, _}, _loader ->
          {:error, reason}

        cache, key, loader ->
          Pleroma.CachexProxy.fetch(cache, key, loader)
      end)

      {response, queries} =
        capture_queries(fn ->
          conn |> recycle() |> get("/users/#{author.nickname}/outbox")
        end)

      assert response.status == 200
      refute Map.has_key?(Jason.decode!(response(response, 200)), "totalItems")
      refute Enum.any?(queries, &String.starts_with?(&1, "SELECT count("))
    end
  end
end

# end of outbox_count_test.exs
