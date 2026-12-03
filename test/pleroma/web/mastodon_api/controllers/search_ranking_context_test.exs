# Unfathomably account-search continuation context
# File: search_ranking_context_test.exs
# Purpose: exercise encrypted continuation, expiry and current visibility.
# Does not contact providers or publish production activity.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.MastodonAPI.SearchRankingContextTest do
  use Pleroma.Web.ConnCase

  alias Pleroma.FASP.AccountSearch
  alias Pleroma.Nostr.Search, as: NostrSearch
  alias Pleroma.Web.Endpoint

  import Mock
  import Pleroma.Factory

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    oauth_access(["read:accounts"])
  end

  for provider <- [:fasp, :nostr] do
    @tag provider: provider
    test "#{provider} HTTP continuation survives cache loss without another discovery", %{
      conn: conn,
      provider: provider
    } do
      accounts = for _index <- 1..4, do: insert(:user, name: "Ranking Context Fixture")
      promoted = hd(accounts)

      with_mocks [
        {AccountSearch, [:passthrough],
         [user_ids: fn _q, _limit -> if provider == :fasp, do: [promoted.id], else: [] end]},
        {NostrSearch, [:passthrough],
         [
           profile_user_ids: fn _q, _limit ->
             if provider == :nostr, do: [promoted.id], else: []
           end
         ]}
      ] do
        first = get(conn, "/api/v1/accounts/search", %{q: "Ranking Context Fixture", limit: 2})
        first_accounts = json_response_and_validate_schema(first, 200)
        assert get_resp_header(first, "cache-control") == ["private, no-store"]
        next = continuation(first)
        assert is_binary(next["ranking_token"])

        Cachex.clear(:web_resp_cache)
        second = get(conn, "/api/v1/accounts/search", next)
        second_accounts = json_response_and_validate_schema(second, 200)
        ids = Enum.map(first_accounts ++ second_accounts, & &1["id"])

        assert length(Enum.uniq(ids)) == 4
        assert Enum.sort(ids) == Enum.sort(Enum.map(accounts, & &1.id))
        assert :meck.num_calls(AccountSearch, :user_ids, [:_, :_]) == 1
        assert :meck.num_calls(NostrSearch, :profile_user_ids, [:_, :_]) == 1
      end
    end
  end

  test "cross-origin clients can observe the expiry marker", %{conn: conn} do
    rejected =
      conn
      |> put_req_header("origin", "https://client.example")
      |> get("/api/v1/accounts/search", %{q: "fixture", ranking_token: "tampered"})

    assert json_response_and_validate_schema(rejected, 410)["error"] =~ "expired"
    [exposed] = get_resp_header(rejected, "access-control-expose-headers")
    assert String.downcase(exposed) =~ "x-search-ranking-expired"
  end

  test "tokens reject changed query, limit, filters and viewer", %{conn: conn} do
    for _index <- 1..3, do: insert(:user, name: "Bound Ranking Fixture")
    first = get(conn, "/api/v1/accounts/search", %{q: "Bound Ranking Fixture", limit: 1})
    assert json_response_and_validate_schema(first, 200) != []
    next = continuation(first)

    for changes <- [%{"q" => "different"}, %{"limit" => "2"}, %{"following" => "true"}] do
      rejected = get(conn, "/api/v1/accounts/search", Map.merge(next, changes))
      assert json_response_and_validate_schema(rejected, 410)["error"] =~ "expired"
      assert get_resp_header(rejected, "x-search-ranking-expired") == ["true"]
    end

    %{conn: other} = oauth_access(["read:accounts"])
    assert other |> get("/api/v1/accounts/search", next) |> json_response_and_validate_schema(410)
  end

  test "expired and malformed tokens are explicit errors, not empty accounts", %{conn: conn} do
    for _index <- 1..2, do: insert(:user, name: "Expiry Ranking Fixture")
    first = get(conn, "/api/v1/accounts/search", %{q: "Expiry Ranking Fixture", limit: 1})
    assert json_response_and_validate_schema(first, 200) != []
    next = continuation(first)

    {:ok, data} =
      Phoenix.Token.decrypt(Endpoint, "account-search-ranking-v1", next["ranking_token"])

    expired =
      Phoenix.Token.encrypt(Endpoint, "account-search-ranking-v1", data,
        signed_at: System.system_time(:second) - 301,
        max_age: 300
      )

    for token <- [expired, "tampered"] do
      rejected = get(conn, "/api/v1/accounts/search", Map.put(next, "ranking_token", token))
      assert json_response_and_validate_schema(rejected, 410)["error"] =~ "expired"
    end
  end

  test "saved ranking hints do not restore a deactivated account", %{conn: conn} do
    accounts = for _index <- 1..2, do: insert(:user, name: "Visibility Ranking Fixture")
    first = get(conn, "/api/v1/accounts/search", %{q: "Visibility Ranking Fixture", limit: 1})
    [shown] = json_response_and_validate_schema(first, 200)
    target = Enum.find(accounts, &(&1.id == shown["id"]))
    assert {:ok, _} = target |> Ecto.Changeset.change(is_active: false) |> Pleroma.Repo.update()

    params = first |> continuation() |> Map.put("offset", "0")

    current =
      conn |> get("/api/v1/accounts/search", params) |> json_response_and_validate_schema(200)

    refute Enum.any?(current, &(&1["id"] == target.id))
  end

  defp continuation(conn) do
    [header] = get_resp_header(conn, "link")
    [_, url] = Regex.run(~r/<([^>]+)>; rel="next"/, header)
    url |> URI.parse() |> Map.fetch!(:query) |> Plug.Conn.Query.decode()
  end
end

# end of search_ranking_context_test.exs
