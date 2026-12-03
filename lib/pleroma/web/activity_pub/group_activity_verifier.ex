# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.GroupActivityVerifier do
  @moduledoc """
  Selects the authoritative activity from a FEP-1b12 group wrapper.

  The enclosing Announce identifier must belong to its signed actor's origin.
  An inline activity is trusted directly only when it is authored by that
  actor. Activities attributed to another actor, even on the same host, are
  forwarding hints: the canonical activity is fetched from its own identifier
  before the normal incoming validators apply it. This prevents a group key
  from impersonating another account hosted beside the group.

  A same-origin remote Group may opt into a narrower Create fallback when its
  server cannot dereference activity identifiers. That path uses only the
  canonical object fetched by its own identifier and requires an exact author
  attribution match; it does not trust the forwarded body or activity ID.

  A same-origin vote whose activity identifier is missing may instead be
  confirmed through its canonical Announce at the voter's own origin. That
  fetched wrapper must preserve the announcer, vote identifier, type, author
  and target. A signed forwarded body alone never establishes that proof.

  A Delete fallback additionally requires an already cached, author-owned
  object in this group and an author-origin fetch confirming that it is gone.
  A missing activity identifier alone never authorizes a deletion.

  Known groups may separately opt into verified moderation for a still-live
  target. Both cached and fresh author-origin objects must name this group,
  and its own moderator collection must currently list the claimed actor.
  This is scoped group authority, not proof of a forwarded author's signature.

  Some older group implementations omit the embedded activity identifier. Such
  an activity is accepted only when it is authored by the wrapper actor.
  """

  alias Pleroma.Object
  alias Pleroma.Object.Fetcher
  alias Pleroma.Web.ActivityPub.GroupModerationAuthority
  alias Pleroma.Web.ActivityPub.Utils

  @type verification_error ::
          {:reject, :invalid_group_activity}
          | {:reject, :group_activity_origin_mismatch}
          | term()

  @typep fetcher :: (String.t() -> {:ok, map()} | {:error, term()})

  @spec canonicalize(map(), map(), fetcher(), keyword()) ::
          {:ok, map()} | {:error, verification_error() | term()}
  def canonicalize(
        announce,
        activity,
        fetcher \\ &Fetcher.fetch_and_contain_remote_object_from_id/1,
        options \\ []
      )

  def canonicalize(%{} = announce, %{} = activity, fetcher, options)
      when is_function(fetcher, 1) and is_list(options) do
    announce_id = Utils.get_ap_id(announce)
    announce_actor = Utils.get_ap_id(announce["actor"])
    activity_id = Utils.get_ap_id(activity)
    activity_actor = Utils.get_ap_id(activity["actor"])

    cond do
      is_binary(announce_id) and not same_origin?(announce_id, announce_actor) ->
        {:error, {:reject, :group_activity_origin_mismatch}}

      not is_nil(activity_id) and not same_origin?(activity_id, activity_actor) ->
        # An attacker-owned activity ID does not authenticate a victim actor,
        # even when the outer group owns that ID or its endpoint serves JSON.
        {:error, {:reject, :group_activity_origin_mismatch}}

      activity_actor == announce_actor and same_origin?(announce_id, activity_id) ->
        {:ok, activity}

      valid_uri?(activity_id) ->
        fetch_canonical(announce, activity, activity_id, fetcher, options)

      activity_actor == announce_actor and
          same_origin?(announce_id || announce_actor, activity_actor) ->
        {:ok, activity}

      true ->
        {:error, {:reject, :invalid_group_activity}}
    end
  end

  def canonicalize(_, _, _, _), do: {:error, {:reject, :invalid_group_activity}}

  defp fetch_canonical(announce, activity, activity_id, fetcher, options) do
    case fetcher.(activity_id) do
      {:ok, %{"id" => ^activity_id, "type" => type} = canonical} ->
        if type == activity["type"] and
             Utils.get_ap_id(canonical["actor"]) == Utils.get_ap_id(activity["actor"]) and
             same_origin?(activity_id, Utils.get_ap_id(canonical["actor"])) do
          {:ok, canonical}
        else
          {:error, {:reject, :group_activity_origin_mismatch}}
        end

      {:ok, %{"id" => object_id} = canonical} ->
        error = {:error, {:reject, :group_activity_origin_mismatch}}

        cond do
          canonical_fragment_delete_alias?(activity, object_id) and
              Keyword.get(options, :allow_same_origin_delete_object_fallback, false) ->
            # A fragment is not a separately dereferenceable HTTP resource.
            # Reuse the existing cached-owner, fresh-object and moderator
            # proof; a successful object response alone grants no authority.
            fetch_canonical_delete_object(announce, activity, fetcher, options, error)

          canonical_create_object_alias?(activity, canonical) ->
            fetch_canonical_create_object(announce, activity, fetcher, options, error)

          true ->
            error
        end

      {:ok, canonical} ->
        error = {:error, {:reject, :group_activity_origin_mismatch}}

        # A fragment identifies an activity within its canonical object, but
        # is not sent in an HTTP request. Some peers therefore return that
        # object instead of a Create when the activity URI is dereferenced.
        # Reuse the opt-in, same-origin object/author verification rather than
        # trusting the forwarded body or allowing arbitrary activity aliases.
        if canonical_create_object_alias?(activity, canonical) do
          fetch_canonical_create_object(announce, activity, fetcher, options, error)
        else
          error
        end

      {:error, _reason} = error ->
        cond do
          error == {:error, :not_found} and activity["type"] in ~w(Like Dislike Undo) and
              Keyword.get(options, :allow_same_origin_vote_announce_fallback, false) ->
            fetch_canonical_vote_announce(announce, activity, fetcher, error)

          activity["type"] == "Delete" and
              Keyword.get(options, :allow_same_origin_delete_object_fallback, false) ->
            fetch_canonical_delete_object(announce, activity, fetcher, options, error)

          true ->
            fetch_canonical_create_object(announce, activity, fetcher, options, error)
        end

      _other ->
        {:error, {:reject, :invalid_group_activity}}
    end
  end

  defp canonical_create_object_alias?(
         %{"type" => "Create", "id" => activity_id, "object" => %{"id" => object_id}},
         %{"id" => canonical_id}
       )
       when is_binary(activity_id) and is_binary(object_id) and object_id == canonical_id do
    case String.split(activity_id, "#", parts: 2) do
      [^object_id, fragment] when fragment != "" -> true
      _ -> false
    end
  end

  defp canonical_create_object_alias?(_activity, _canonical), do: false

  defp canonical_fragment_delete_alias?(
         %{"id" => activity_id, "type" => "Delete", "object" => object_id},
         canonical_id
       )
       when is_binary(activity_id) and is_binary(object_id) and canonical_id == object_id do
    case String.split(activity_id, "#", parts: 2) do
      [^object_id, fragment] when fragment != "" -> true
      _ -> false
    end
  end

  defp canonical_fragment_delete_alias?(_activity, _canonical_id), do: false

  defp fetch_canonical_vote_announce(announce, activity, fetcher, activity_error) do
    announce_id = Utils.get_ap_id(announce)
    group_id = Utils.get_ap_id(announce["actor"])
    actor_id = Utils.get_ap_id(activity["actor"])

    # Some servers publish the containing Announce but not its individual vote
    # URI. Retrieve that server's copy, not another assertion by the Group key.
    # This cannot authenticate a voter hosted independently of the announcer.
    if announce["type"] == "Announce" and same_origin?(announce_id, group_id) and
         same_origin?(announce_id, actor_id) do
      case fetcher.(announce_id) do
        {:ok, %{"id" => ^announce_id, "type" => "Announce", "object" => %{} = vote} = canonical} ->
          if Utils.get_ap_id(canonical["actor"]) == group_id and
               Utils.get_ap_id(vote) == Utils.get_ap_id(activity) and
               vote["type"] == activity["type"] and
               Utils.get_ap_id(vote["actor"]) == actor_id and
               vote["object"] == activity["object"] do
            {:ok, vote}
          else
            {:error, {:reject, :group_activity_origin_mismatch}}
          end

        {:ok, _other} ->
          {:error, {:reject, :group_activity_origin_mismatch}}

        _other ->
          activity_error
      end
    else
      activity_error
    end
  end

  defp fetch_canonical_create_object(announce, activity, fetcher, options, activity_error) do
    if Keyword.get(options, :allow_same_origin_create_object_fallback, false) do
      fetch_canonical_create_object(announce, activity, fetcher, activity_error)
    else
      activity_error
    end
  end

  defp fetch_canonical_create_object(
         %{"id" => announce_id, "actor" => announce_actor},
         %{
           "id" => activity_id,
           "type" => "Create",
           "actor" => activity_actor,
           "object" => %{"id" => object_id, "type" => object_type} = _embedded_object
         } = activity,
         fetcher,
         _activity_error
       )
       when is_binary(announce_id) and is_binary(activity_id) and is_binary(object_id) and
              is_function(fetcher, 1) do
    announce_actor = Utils.get_ap_id(announce_actor)
    activity_actor = Utils.get_ap_id(activity_actor)

    if same_origin?(announce_id, announce_actor) and
         same_origin?(announce_actor, activity_actor) and
         same_origin?(activity_id, activity_actor) and
         same_origin?(object_id, activity_actor) do
      case fetcher.(object_id) do
        {:ok, %{"id" => ^object_id, "type" => ^object_type} = canonical_object} ->
          if attributed_to_actor?(canonical_object, activity_actor) do
            {:ok,
             reconstruct_group_create(announce_id, activity, activity_actor, canonical_object)}
          else
            {:error, {:reject, :group_activity_origin_mismatch}}
          end

        {:ok, _canonical_object} ->
          {:error, {:reject, :group_activity_origin_mismatch}}

        {:error, _reason} = error ->
          error

        _other ->
          {:error, {:reject, :invalid_group_activity}}
      end
    else
      {:error, {:reject, :group_activity_origin_mismatch}}
    end
  end

  defp fetch_canonical_create_object(_announce, _activity, _fetcher, activity_error),
    do: activity_error

  defp fetch_canonical_delete_object(announce, activity, fetcher, options, activity_error) do
    announce_id = Utils.get_ap_id(announce)
    group_id = Utils.get_ap_id(announce["actor"])
    actor_id = Utils.get_ap_id(activity["actor"])
    object_id = Utils.get_ap_id(activity["object"])

    with true <- same_origin?(announce_id, group_id),
         true <- same_origin?(group_id, actor_id),
         true <- same_origin?(activity["id"], actor_id),
         %Object{data: %{"actor" => owner_id} = cached} <- Object.get_by_ap_id(object_id),
         true <- cached_group_recipient?(cached, group_id),
         author_owned? <- owner_id == actor_id and same_origin?(object_id, actor_id),
         moderation_authorized? <-
           not author_owned? and
             group_moderation_authorized?(group_id, actor_id, cached, fetcher, options),
         true <- author_owned? or moderation_authorized? do
      case fetcher.(object_id) do
        {:error, :not_found} ->
          {:ok, reconstruct_group_delete(announce_id, actor_id, object_id, cached)}

        {:ok, %{"id" => ^object_id, "type" => "Tombstone"}} ->
          {:ok, reconstruct_group_delete(announce_id, actor_id, object_id, cached)}

        {:ok, %{"id" => ^object_id} = canonical} ->
          if confirmed_group_context?(cached, canonical, group_id) and
               (moderation_authorized? or
                  group_moderation_authorized?(group_id, actor_id, cached, fetcher, options)) do
            {:ok, reconstruct_group_delete(announce_id, actor_id, object_id, cached)}
          else
            activity_error
          end

        _other ->
          activity_error
      end
    else
      _other -> {:error, {:reject, :group_activity_origin_mismatch}}
    end
  end

  defp group_moderation_authorized?(group_id, actor_id, cached, fetcher, options) do
    # The normal object fetcher rejects idless documents by design. Moderator
    # roots use the existing contained collection fetcher instead; injected
    # fetchers still own all requests in isolated verification tests.
    fetcher =
      if fetcher == (&Fetcher.fetch_and_contain_remote_object_from_id/1),
        do: &Fetcher.fetch_and_contain_remote_collection_from_id/1,
        else: fetcher

    # Actor and catalogue-object deletion use their own authority models.
    # Group membership only grants moderation over ordinary discussion posts.
    Keyword.get(options, :allow_group_moderation_delete_fallback, false) and
      cached["type"] in ~w(Note Page Article Question Answer Audio Video Event) and
      same_origin?(cached["id"], cached["actor"]) and group_audience?(cached, group_id) and
      GroupModerationAuthority.moderator?(group_id, actor_id, fetcher)
  end

  defp confirmed_group_context?(cached, canonical, group_id) do
    canonical["type"] == cached["type"] and
      attributed_to_actor?(canonical, cached["actor"]) and
      group_audience?(cached, group_id) and group_audience?(canonical, group_id)
  end

  defp group_audience?(object, group_id) do
    object
    |> Map.get("audience")
    |> List.wrap()
    |> Enum.any?(&(Utils.get_ap_id(&1) == group_id))
  end

  defp cached_group_recipient?(object, group_id) do
    Enum.any?(["to", "cc", "audience"], fn field ->
      object
      |> Map.get(field)
      |> List.wrap()
      |> Enum.any?(&(Utils.get_ap_id(&1) == group_id))
    end)
  end

  defp reconstruct_group_delete(announce_id, actor_id, object_id, cached) do
    cached
    |> Map.take(["to", "cc", "audience"])
    |> Map.merge(%{
      "id" => "#{announce_id}#unfathomably-forwarded-delete",
      "type" => "Delete",
      "actor" => actor_id,
      "object" => object_id
    })
  end

  defp reconstruct_group_create(announce_id, activity, actor_id, canonical_object) do
    activity
    |> Map.take(["@context"])
    |> Map.merge(%{
      "id" => "#{announce_id}#unfathomably-forwarded-create",
      "type" => "Create",
      "actor" => actor_id,
      "object" => canonical_object
    })
    |> Map.merge(Map.take(canonical_object, ["to", "cc", "audience"]))
  end

  defp attributed_to_actor?(object, actor_id) do
    object
    |> Map.get("attributedTo")
    |> List.wrap()
    |> Enum.any?(&(Utils.get_ap_id(&1) == actor_id))
  end

  defp same_origin?(left, right) when is_binary(left) and is_binary(right) do
    with %URI{scheme: left_scheme, host: left_host, userinfo: nil} = left_uri <- URI.parse(left),
         %URI{scheme: right_scheme, host: right_host, userinfo: nil} = right_uri <-
           URI.parse(right),
         true <- left_scheme in ["http", "https"],
         true <- right_scheme == left_scheme,
         true <- is_binary(left_host) and is_binary(right_host) do
      String.downcase(left_host) == String.downcase(right_host) and
        effective_port(left_uri) == effective_port(right_uri)
    else
      _ -> false
    end
  rescue
    URI.Error -> false
  end

  defp same_origin?(_left, _right), do: false

  defp valid_uri?(uri) when is_binary(uri) do
    case URI.parse(uri) do
      %URI{scheme: scheme, host: host, userinfo: nil}
      when scheme in ["http", "https"] and is_binary(host) and host != "" ->
        true

      _other ->
        false
    end
  rescue
    URI.Error -> false
  end

  defp valid_uri?(_uri), do: false

  defp effective_port(%URI{port: nil, scheme: scheme}), do: URI.default_port(scheme)
  defp effective_port(%URI{port: port}), do: port
end

# end of group_activity_verifier.ex
