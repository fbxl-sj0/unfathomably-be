# Project: Unfathomably BE
# File: trending_statuses_controller.ex
# Purpose: Return a bounded, viewer-safe ranking of recently engaged posts.
# Responsibilities: Select cached public roots and rank recent Like/Announce activity.
# Intentionally does not contain remote fetching, subscriptions, or anonymous trends.
defmodule Pleroma.Web.MastodonAPI.TrendingStatusesController do
  use Pleroma.Web, :controller

  import Ecto.Query, only: [where: 3, select: 3, from: 2]

  alias OpenApiSpex.Operation
  alias OpenApiSpex.Schema
  alias Pleroma.Activity
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.User.Query, as: UserQuery
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.ActivityPub.Visibility
  alias Pleroma.Web.ApiSpec.Schemas.Status
  alias Pleroma.Web.MastodonAPI.StatusView

  plug(Pleroma.Web.ApiSpec.CastAndValidate)

  plug(
    Pleroma.Web.Plugs.OAuthScopesPlug,
    %{scopes: ["read:statuses"], fallback: :proceed_unauthenticated}
  )

  @lookback_seconds 7 * 24 * 60 * 60
  @candidate_limit 500
  @result_limit 20
  @author_limit 2
  @minimum_interactions 2
  @status_types ~w(Note Article Page Video Image Question)

  def open_api_operation(:index) do
    %Operation{
      tags: ["Timelines"],
      summary: "Trending statuses",
      operationId: "TrendingStatusesController.index",
      responses: %{
        200 =>
          Operation.response(
            "Array of Status",
            "application/json",
            %Schema{type: :array, items: Status}
          )
      }
    }
  end

  def index(conn, _params) do
    case conn.assigns[:user] do
      %User{} = user ->
        conn
        |> json(
          StatusView.render("index.json", %{
            activities: trending_activities(user),
            for: user,
            as: :activity
          })
        )

      _ ->
        json(conn, [])
    end
  end

  defp trending_activities(user) do
    now = NaiveDateTime.utc_now()
    since = NaiveDateTime.add(now, -@lookback_seconds, :second)

    candidates =
      %{type: ["Create"], user: user, limit: @candidate_limit}
      |> ActivityPub.fetch_public_activities()
      |> Repo.preload(:object)
      |> Enum.flat_map(&candidate(&1, user, since))
      |> Enum.uniq_by(& &1.object_id)

    object_ids = Enum.map(candidates, & &1.object_id)

    if object_ids == [] do
      []
    else
      discoverable_actors = discoverable_actors(candidates)
      interaction_counts = interaction_counts(object_ids, since)

      candidates
      |> Enum.filter(&MapSet.member?(discoverable_actors, &1.activity.actor))
      |> Enum.map(fn candidate ->
        count = Map.get(interaction_counts, candidate.object_id, 0)
        age_hours = max(age_seconds(candidate.activity.inserted_at, now), 0) / 3600

        {candidate.activity, count, count / (1 + age_hours)}
      end)
      |> Enum.filter(fn {_activity, count, _score} -> count >= @minimum_interactions end)
      |> Enum.sort_by(fn {activity, count, score} -> {-score, -count, activity.id} end)
      |> limit_per_author()
      |> Enum.take(@result_limit)
    end
  end

  defp candidate(activity, user, since) do
    with %Pleroma.Object{data: data} <- activity.object,
         true <- recent?(activity.inserted_at, since),
         true <- data["type"] in @status_types,
         true <- data["inReplyTo"] in [nil, ""],
         true <- data["sensitive"] != true,
         true <- is_binary(data["id"]),
         true <- Visibility.visible_for_user?(activity, user) do
      [%{activity: activity, object_id: data["id"]}]
    else
      _ -> []
    end
  end

  defp recent?(%NaiveDateTime{} = timestamp, since),
    do: NaiveDateTime.compare(timestamp, since) != :lt

  defp recent?(%DateTime{} = timestamp, since) do
    timestamp
    |> DateTime.to_naive()
    |> recent?(since)
  end

  defp recent?(_timestamp, _since), do: false

  defp age_seconds(%NaiveDateTime{} = timestamp, now),
    do: NaiveDateTime.diff(now, timestamp, :second)

  defp age_seconds(%DateTime{} = timestamp, now) do
    timestamp
    |> DateTime.to_naive()
    |> age_seconds(now)
  end

  defp age_seconds(_timestamp, _now), do: @lookback_seconds

  defp discoverable_actors(candidates) do
    actor_ids = candidates |> Enum.map(& &1.activity.actor) |> Enum.uniq()

    UserQuery.build(%{is_discoverable: true})
    |> where([user], user.ap_id in ^actor_ids)
    |> select([user], user.ap_id)
    |> Repo.all()
    |> MapSet.new()
  end

  defp interaction_counts(object_ids, since) do
    from(activity in Activity,
      where: fragment("(?)->>'type' IN ('Like', 'Announce')", activity.data),
      where: fragment("associated_object_id((?)) = ANY(?)", activity.data, ^object_ids),
      where: activity.inserted_at >= ^since,
      group_by: fragment("associated_object_id((?))", activity.data),
      select: {fragment("associated_object_id((?))", activity.data), count(activity.id)}
    )
    |> Repo.all()
    |> Map.new()
  end

  defp limit_per_author(ranked) do
    {activities, _authors} =
      Enum.reduce(ranked, {[], %{}}, fn {activity, _count, _score}, {selected, authors} ->
        count = Map.get(authors, activity.actor, 0)

        if count < @author_limit do
          {[activity | selected], Map.put(authors, activity.actor, count + 1)}
        else
          {selected, authors}
        end
      end)

    Enum.reverse(activities)
  end
end

# End of trending_statuses_controller.ex
