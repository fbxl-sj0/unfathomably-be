# Project: Unfathomably interaction race qualification
# File: qualification_interaction_race_test.exs
# Purpose: Preserve another actor's interaction across a real competing writer.
# Responsibilities: Owned fixtures, observed SQL waits and current metadata.
# Does not claim signed federation, notifications or browser workflow proof.

defmodule Pleroma.QualificationInteractionRaceTest do
  use ExUnit.Case, async: false

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.QualificationCluster, as: Cluster
  alias Pleroma.QualificationRelationshipWriter, as: Writer
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.Utils

  @moduletag :ha_qualification

  for {kind, add, remove, field, counter} <- [
        {:like, :add_like_to_object, :remove_like_from_object, "likes", "like_count"},
        {:boost, :add_announce_to_object, :remove_announce_from_object, "announcements",
         "announcement_count"},
        {:emoji, :add_emoji_reaction_to_object, :remove_emoji_reaction_from_object, "reactions",
         "reaction_count"},
        {:participation, :add_participation_to_object, :remove_participation_from_object,
         "participations", "participation_count"}
      ] do
    test "#{kind} removal preserves the concurrently added actor and metadata" do
      Cluster.with_cluster(fn cluster ->
        users = Cluster.users(cluster, [:first, :second])

        stale =
          Cluster.committed(fn ->
            {:ok, object} =
              Repo.transaction(fn ->
                uri = "https://qualification.invalid/objects/" <> cluster.schema
                object = Repo.insert!(%Object{data: %{"id" => uri, "type" => "Note"}})

                envelope =
                  Repo.insert!(%Activity{
                    actor: users.first.ap_id,
                    local: true,
                    data: %{
                      "id" => uri <> "/create",
                      "type" => "Create",
                      "actor" => users.first.ap_id,
                      "object" => uri
                    }
                  })

                Cluster.own_event(cluster, envelope, object)
                {:ok, one} = apply(Utils, unquote(add), [activity(users.first), object])

                one
                |> Ecto.Changeset.change(data: Map.put(one.data, "summary", "Competing metadata"))
                |> Repo.update!()

                one
              end)

            object
          end)

        {:ok, writer} =
          Cluster.call(cluster, :b, Writer, :start_interaction, [
            unquote(add),
            activity(users.second),
            stale
          ])

        backend = Cluster.call(cluster, :b, Writer, :await, [writer])

        task =
          Task.async(fn ->
            Cluster.call(cluster, :a, Utils, unquote(remove), [activity(users.first), stale])
          end)

        try do
          assert waiting_for_writer?(backend)
          assert {:ok, {:ok, _}} = Cluster.call(cluster, :b, Writer, :release, [writer])
          assert {:ok, remaining} = Task.await(task, 8_000)
          assert actors(remaining, unquote(field)) == [users.second.ap_id]
          assert remaining.data[unquote(counter)] == 1
          assert remaining.data["summary"] == "Competing metadata"
        after
          Task.shutdown(task, :brutal_kill)
          Cluster.call(cluster, :b, GenServer, :stop, [writer])
        end
      end)
    end
  end

  defp activity(user), do: %Activity{data: %{"actor" => user.ap_id, "content" => "\u{1F44D}"}}

  defp actors(object, "reactions"),
    do: Enum.flat_map(object.data["reactions"] || [], fn [_, users, _] -> users end)

  defp actors(object, field), do: object.data[field] || []

  defp waiting_for_writer?(backend, retries \\ 100)
  defp waiting_for_writer?(_backend, 0), do: false

  defp waiting_for_writer?(backend, retries) do
    %{rows: [[waiting]]} =
      Repo.query!(
        "SELECT EXISTS (SELECT 1 FROM pg_stat_activity WHERE datname = current_database() " <>
          "AND wait_event_type = 'Lock' AND $1::int = ANY(pg_blocking_pids(pid)))",
        [backend]
      )

    if waiting do
      true
    else
      Process.sleep(10)
      waiting_for_writer?(backend, retries - 1)
    end
  end
end

# end of qualification_interaction_race_test.exs
