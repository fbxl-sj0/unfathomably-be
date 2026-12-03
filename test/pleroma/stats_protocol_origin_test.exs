# Project: Unfathomably instance statistics
# File: stats_protocol_origin_test.exs
# Purpose: Count native accounts rather than locally hosted remote identities.
# Responsibilities: Protocol-origin parity in cached and SQL statistics.
# Does not publish production content or benchmark aggregate query performance.

defmodule Pleroma.StatsProtocolOriginTest do
  use Pleroma.DataCase, async: false

  import Mock
  import Pleroma.Factory

  alias Pleroma.ATProto.Identity
  alias Pleroma.Diaspora.Entity, as: DiasporaEntity
  alias Pleroma.Nostr.Entity, as: NostrEntity
  alias Pleroma.Stats
  alias Pleroma.Stats.NativeProjection
  alias Pleroma.Web.CommonAPI

  @cache_keys [{Stats, :weekly_activity}, {Stats, :compatibility_site_stats}]

  setup do
    previous = Enum.map(@cache_keys, &{&1, :persistent_term.get(&1, :absent)})
    Enum.each(@cache_keys, &:persistent_term.erase/1)

    on_exit(fn ->
      Enum.each(previous, fn
        {key, :absent} -> :persistent_term.erase(key)
        {key, value} -> :persistent_term.put(key, value)
      end)
    end)

    :ok
  end

  test "cached status and account counts exclude all three remote protocol origins" do
    %{stats: before} = Stats.calculate_stat_data()
    native = insert(:user, note_count: 7)
    mirrors = Enum.map([:nostr, :atproto, :diaspora], &mirror(&1, :person))
    Enum.each(mirrors, &Repo.update!(Ecto.Changeset.change(&1, note_count: 11)))

    %{stats: after_insert} = Stats.calculate_stat_data()
    assert after_insert.status_count - before.status_count == 7
    assert after_insert.user_count - before.user_count == 1
    assert native.local
  end

  test "weekly posts and registrations count native accounts, not mirror projections" do
    {:ok, %{weekly_activity: before}} = NativeProjection.calculate()
    native = insert(:user)
    mirrors = Enum.map([:nostr, :atproto, :diaspora], &mirror(&1, :person))

    Enum.each([native | mirrors], fn user ->
      assert {:ok, _} = CommonAPI.post(user, %{status: "Private statistics fixture"})
    end)

    Stats.refresh_compatibility_site_stats()
    weeks = Stats.get_weekly_activity()
    assert length(weeks) == 12
    assert weekly_total(weeks, :statuses) - weekly_total(before, :statuses) == 1
    assert weekly_total(weeks, :registrations) - weekly_total(before, :registrations) == 1
  end

  test "compatibility posts, replies, communities and active users exclude mirrors" do
    native = insert(:user)
    _group = insert(:user, actor_type: "Group", is_discoverable: true)
    mirrors = Enum.map([:nostr, :atproto, :diaspora], &mirror(&1, :group))
    {:ok, root} = CommonAPI.post(native, %{status: "Native root"})

    assert {:ok, _} =
             CommonAPI.post(native, %{status: "Native reply", in_reply_to_status_id: root.id})

    Enum.each(mirrors, fn user ->
      assert {:ok, _} = CommonAPI.post(user, %{status: "Mirror root"})

      assert {:ok, _} =
               CommonAPI.post(user, %{status: "Mirror reply", in_reply_to_status_id: root.id})
    end)

    assert %{
             posts: 1,
             comments: 1,
             communities: 1,
             users_active_day: 1,
             users_active_week: 1,
             users_active_month: 1,
             users_active_half_year: 1
           } = Stats.refresh_compatibility_site_stats()
  end

  test "hidden native authors retain activity counts without public community counts" do
    hidden = insert(:user, invisible: true)
    unlisted_group = insert(:user, actor_type: "Group", is_discoverable: false)

    for user <- [hidden, unlisted_group] do
      assert {:ok, _} = CommonAPI.post(user, %{status: "Hidden native statistics fixture"})
    end

    assert %{posts: 2, comments: 0, communities: 0, users_active_day: 2} =
             Stats.refresh_compatibility_site_stats()
  end

  test "bounded pages count every activity even when timestamps are identical" do
    user = insert(:user)
    inserted_at = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)

    for _ <- 1..251 do
      insert(:note_activity, user: user, local: true, inserted_at: inserted_at)
    end

    assert {:ok, %{posts: 251, comments: 0, users_active_day: 1}} = NativeProjection.calculate()
  end

  test "statistics use the canonical activity actor rather than an untrusted JSON copy" do
    native = insert(:user)
    remote = insert(:user, local: false)

    insert(:note_activity,
      user: remote,
      actor: remote.ap_id,
      local: true,
      data_attrs: %{"actor" => native.ap_id}
    )

    assert {:ok, %{posts: 0, comments: 0, users_active_day: 0}} = NativeProjection.calculate()
    Stats.refresh_compatibility_site_stats()
    assert Enum.sum(Enum.map(Stats.get_weekly_activity(), &String.to_integer(&1.statuses))) == 0
  end

  test "internal actors do not enter totals while native service bots still count" do
    internal = insert(:user, nickname: "internal.stats_fixture")
    bot = insert(:user, actor_type: "Service")
    insert(:note_activity, user: internal, local: true)
    insert(:note_activity, user: bot, local: true)

    assert {:ok, %{posts: 1, users_active_day: 1}} = NativeProjection.calculate()
    Stats.refresh_compatibility_site_stats()
    assert Enum.sum(Enum.map(Stats.get_weekly_activity(), &String.to_integer(&1.statuses))) == 1
  end

  test "active windows use activity time and count an author only once" do
    user = insert(:user)

    old =
      NaiveDateTime.utc_now()
      |> NaiveDateTime.add(-45 * 86_400)
      |> NaiveDateTime.truncate(:second)

    insert(:note_activity, user: user, local: true, inserted_at: old)
    insert(:note_activity, user: user, local: true, inserted_at: old)

    assert {:ok,
            %{
              posts: 2,
              users_active_day: 0,
              users_active_week: 0,
              users_active_month: 0,
              users_active_half_year: 1
            }} = NativeProjection.calculate()
  end

  test "a timed-out page shrinks without losing or counting its accepted prefix twice" do
    user = insert(:user)
    for _ <- 1..131, do: insert(:note_activity, user: user, local: true)
    key = {:statistics_page_limits, self()}

    with_mock Repo, [:passthrough],
      query: fn sql, parameters, options ->
        if String.starts_with?(sql, "SELECT activity.id") do
          limits = Process.get(key, [])
          Process.put(key, limits ++ [List.last(parameters)])

          if length(limits) == 1 do
            {:error,
             %Postgrex.Error{
               postgres: %{
                 code: :query_canceled,
                 message: "canceling statement due to statement timeout"
               }
             }}
          else
            :meck.passthrough([sql, parameters, options])
          end
        else
          :meck.passthrough([sql, parameters, options])
        end
      end do
      assert {:ok, %{posts: 131, comments: 0, users_active_day: 1}} = NativeProjection.calculate()
      [initial, retried, reduced | _] = Process.get(key)
      assert retried == initial
      assert reduced == max(div(initial, 2), 1)
    end
  end

  test "an administrative query cancellation is not retried as a slow page" do
    user = insert(:user)
    insert(:note_activity, user: user, local: true)
    key = {:statistics_page_calls, self()}

    error = %Postgrex.Error{
      postgres: %{code: :query_canceled, message: "canceling statement due to user request"}
    }

    with_mock Repo, [:passthrough],
      query: fn sql, parameters, options ->
        if String.starts_with?(sql, "SELECT activity.id") do
          Process.put(key, Process.get(key, 0) + 1)
          {:error, error}
        else
          :meck.passthrough([sql, parameters, options])
        end
      end do
      assert {:error, ^error} = NativeProjection.calculate()
      assert Process.get(key) == 1
    end
  end

  test "nonlocal Create pages advance without contributing counts or recent activity" do
    user = insert(:user)
    for _ <- 1..65, do: insert(:note_activity, user: user, local: false)

    old =
      NaiveDateTime.utc_now()
      |> NaiveDateTime.add(-45 * 86_400)
      |> NaiveDateTime.truncate(:second)

    insert(:note_activity, user: user, local: true, inserted_at: old)

    assert {:ok, %{posts: 1, comments: 0, users_active_day: 0, users_active_half_year: 1}} =
             NativeProjection.calculate()
  end

  test "weekly buckets retain empty weeks and exclude older activity" do
    {:ok, %{weekly_activity: before}} = NativeProjection.calculate()

    old =
      NaiveDateTime.utc_now() |> NaiveDateTime.add(-8 * 86_400) |> NaiveDateTime.truncate(:second)

    user = insert(:user, inserted_at: old)
    insert(:note_activity, user: user, local: true)
    insert(:note_activity, user: user, local: true, inserted_at: old)

    insert(:note_activity,
      user: user,
      local: true,
      inserted_at: NaiveDateTime.add(old, -100 * 86_400)
    )

    assert {:ok, %{weekly_activity: weeks}} = NativeProjection.calculate()
    assert length(weeks) == 12
    assert weekly_total(weeks, :statuses) - weekly_total(before, :statuses) == 2
    assert weekly_total(weeks, :registrations) - weekly_total(before, :registrations) == 1
    assert Enum.all?(weeks, &(&1.logins == "0"))

    assert Enum.map(weeks, &String.to_integer(&1.week)) ==
             Enum.sort(Enum.map(weeks, &String.to_integer(&1.week)), :desc)
  end

  defp weekly_total(weeks, key) do
    Enum.sum(Enum.map(weeks, &String.to_integer(Map.fetch!(&1, key))))
  end

  defp mirror(protocol, shape) do
    user =
      insert(:user,
        actor_type: if(shape == :group, do: "Group", else: "Person"),
        is_discoverable: true
      )

    case protocol do
      :nostr ->
        %NostrEntity{}
        |> NostrEntity.changeset(%{
          user_id: user.id,
          kind: if(shape == :group, do: "mirror_group", else: "mirror_profile"),
          pubkey: String.duplicate("b", 64),
          relay_url: "wss://relay.example"
        })
        |> Repo.insert!()

      :atproto ->
        %Identity{}
        |> Identity.changeset(%{user_id: user.id, did: "did:plc:statistics"})
        |> Repo.insert!()

      :diaspora ->
        %DiasporaEntity{}
        |> DiasporaEntity.changeset(%{
          user_id: user.id,
          diaspora_id: "statistics@diaspora.example",
          guid: "statistics-fixture-identity",
          pod_url: "https://diaspora.example",
          public_key: "Private fixture public key"
        })
        |> Repo.insert!()
    end

    user
  end
end

# end of stats_protocol_origin_test.exs
