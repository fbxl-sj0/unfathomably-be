# Project: Unfathomably BE
# File: native_type_array_sql_test.exs
# Purpose: Qualify the indexed native classifier against real PostgreSQL.
# Responsibilities: Type-array parity, opt-outs and bare-Audio eligibility.
# This file does not modify production data or replace HTTP authorization tests.

defmodule Pleroma.Web.ActivityPub.NativeTypeArraySQLTest do
  use Pleroma.DataCase, async: true

  alias Ecto.Adapters.SQL

  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.CustomObject

  test "typed SQL normalization agrees with supported presentation shapes" do
    for {types, family} <- [
          {["Document", "Audio"], "audio"},
          {["Audio", "Document"], "audio"},
          {["Note", "Review"], "books"},
          {["Document", "Book"], "books"},
          {["Document", "Image"], "photo"},
          {["Document", "Video"], "video"},
          {"https://www.w3.org/ns/activitystreams#Audio", "audio"},
          {"as:Audio", "audio"}
        ] do
      data = %{"type" => types, "content" => "A usable native object"}
      assert family(data) == family

      %{rows: [[normalized]]} =
        SQL.query!(
          Repo,
          "SELECT unfathomably_native_typed_data($1::jsonb)",
          [data]
        )

      assert CustomObject.short_type(normalized["type"]) == CustomObject.short_type(types)
    end
  end

  test "type arrays do not bypass publisher opt-outs" do
    for flag <- ["discoverable", "indexable"] do
      refute discoverable(%{"type" => ["Document", "Audio"], flag => false})
    end
  end

  test "coordination namespaces survive ordinary base types in arrays" do
    for type <- ["ValueFlows:Intent", "https://w3id.org/valueflows#Intent", "maid:Offer"] do
      data = %{"type" => ["Note", type], "content" => "A coordination record"}
      assert family(data) == "coordination"
    end
  end

  test "deleted arrays cannot reenter discovery through explicit native metadata" do
    data = %{
      "type" => ["Image", "Tombstone"],
      "_unfathomably_native" => %{"discoverable" => true},
      "https://unfathomably.social/ns#family" => "photo"
    }

    refute discoverable(data)
    assert is_nil(family(data))
  end

  test "bare Audio stays ineligible regardless of its type encoding" do
    for type <- ["Audio", ["Document", "Audio"], "as:Audio"] do
      %{rows: [[eligible]]} =
        SQL.query!(
          Repo,
          "SELECT unfathomably_native_feed_eligible_v2($1::jsonb)",
          [%{"type" => type}]
        )

      refute eligible
    end
  end

  defp discoverable(data) do
    %{rows: [[value]]} =
      SQL.query!(
        Repo,
        "SELECT unfathomably_native_discoverable_v2($1::jsonb)",
        [data]
      )

    value
  end

  defp family(data) do
    %{rows: [[value]]} =
      SQL.query!(Repo, "SELECT unfathomably_native_family_v2($1::jsonb)", [data])

    value
  end
end

# end of native_type_array_sql_test.exs
