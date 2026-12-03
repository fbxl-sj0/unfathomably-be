# Project: Unfathomably cache and JSON persistence
# File: cachex_null_value_integrity_test.exs
# Purpose: Distinguish present null metadata, missing data and tagged cache misses.
# Responsibilities: Use actual Cachex and sandboxed PostgreSQL, not fake KV tables.
# Excludes: Changing Cachex nil read-through semantics or peer CAS guarantees.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.CachexNullValueIntegrityTest do
  use Pleroma.DataCase, async: false

  alias Ecto.Adapters.SQL
  alias Pleroma.CachexProxy
  alias Pleroma.Config
  alias Pleroma.Object
  alias Pleroma.Repo

  setup do
    start_supervised!({Cachex, name: __MODULE__})
    original = Application.fetch_env!(:pleroma, :env)
    on_exit(fn -> Application.put_env(:pleroma, :env, original) end)
    %{cache: __MODULE__}
  end

  test "a stored nil is present when existence is queried explicitly", %{cache: cache} do
    assert {:ok, true} = CachexProxy.put(cache, :present, nil)
    assert {:ok, true} = CachexProxy.exists?(cache, :present)
    assert {:ok, nil} = CachexProxy.get(cache, :present)
    assert {:ok, false} = CachexProxy.exists?(cache, :missing)
    assert {:ok, nil} = CachexProxy.get(cache, :missing)
  end

  test "tagged negative results avoid repeated production fallback", %{cache: cache} do
    Config.put(:env, :prod)
    parent = self()

    fallback = fn ->
      send(parent, :fallback)
      {:commit, {:error, :not_found}}
    end

    assert {:commit, {:error, :not_found}} = CachexProxy.fetch(cache, :unavailable, fallback)
    assert_receive :fallback
    assert {:ok, {:error, :not_found}} = CachexProxy.fetch(cache, :unavailable, fallback)
    refute_receive :fallback
  end

  test "test-owned fallback uses the same negative-result representation", %{cache: cache} do
    Config.put(:env, :test)
    parent = self()

    fallback = fn key ->
      send(parent, {:fallback, key})
      {:commit, {:error, :not_found}}
    end

    assert {:commit, {:error, :not_found}} = CachexProxy.fetch(cache, :unavailable, fallback)
    assert_receive {:fallback, :unavailable}
    assert {:ok, {:error, :not_found}} = CachexProxy.fetch(cache, :unavailable, fallback)
    refute_receive {:fallback, _}
  end

  test "expired negative entries can recover and be overwritten", %{cache: cache} do
    Config.put(:env, :prod)
    assert {:ok, true} = CachexProxy.put(cache, :recovering, {:error, :not_found})

    assert {:ok, true} =
             CachexProxy.expire_at(cache, :recovering, System.system_time(:millisecond) - 1)

    assert {:commit, "available"} =
             CachexProxy.fetch(cache, :recovering, fn -> {:commit, "available"} end)

    assert {:ok, "available"} = CachexProxy.get(cache, :recovering)
    assert {:ok, true} = CachexProxy.put(cache, :recovering, false)

    assert {:ok, false} =
             CachexProxy.fetch(cache, :recovering, fn -> flunk("false is not a miss") end)
  end

  test "database JSON null remains a present field distinct from missing metadata" do
    present = object(%{"summary" => nil})
    missing = object(%{})
    assert Map.has_key?(Repo.get!(Object, present.id).data, "summary")
    refute Map.has_key?(Repo.get!(Object, missing.id).data, "summary")

    assert %{rows: [[true, "null", false]]} = summary_state(present)
    assert %{rows: [[false, nil, true]]} = summary_state(missing)
    Repo.delete!(present)
    assert %{rows: []} = summary_state(present)
  end

  test "nullable object metadata can be overwritten in either direction" do
    object = object(%{"summary" => "available"})

    object =
      object
      |> Ecto.Changeset.change(data: Map.put(object.data, "summary", nil))
      |> Repo.update!()

    assert %{rows: [[true, "null", false]]} = summary_state(object)

    object =
      object
      |> Ecto.Changeset.change(data: Map.put(object.data, "summary", "available again"))
      |> Repo.update!()

    assert Repo.get!(Object, object.id).data["summary"] == "available again"
    assert %{rows: [[true, "string", false]]} = summary_state(object)
  end

  test "nil read-through behavior is consistent in production and test modes", %{cache: cache} do
    # Cachex intentionally treats nil as a read-through miss. Native negative
    # caching uses tagged tuples, not nil; do not silently change the provider.
    for mode <- [:prod, :test] do
      Config.put(:env, mode)
      key = {mode, :nil_value}
      assert {:ok, true} = CachexProxy.put(cache, key, nil)

      assert {:commit, {:present, nil}} =
               CachexProxy.fetch(cache, key, fn -> {:commit, {:present, nil}} end)

      assert {:ok, {:present, nil}} =
               CachexProxy.fetch(cache, key, fn -> flunk("tagged nil is present") end)
    end
  end

  defp object(fields) do
    data =
      Map.merge(
        %{"id" => "https://native145.invalid/#{Ecto.UUID.generate()}", "type" => "Note"},
        fields
      )

    Repo.insert!(%Object{data: data})
  end

  defp summary_state(object) do
    SQL.query!(
      Repo,
      "SELECT data ? 'summary', jsonb_typeof(data->'summary'), " <>
        "data->'summary' IS NULL FROM objects WHERE data->>'id' = $1",
      [object.data["id"]]
    )
  end
end

# End of cachex_null_value_integrity_test.exs
