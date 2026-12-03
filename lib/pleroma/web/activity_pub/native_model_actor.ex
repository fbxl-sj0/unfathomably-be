# Unfathomably BE
# ----------------
#
# File: native_model_actor.ex
#
# Purpose:
#   Give a locally published 3D model the followable actor identity expected by
#   Manyfold without turning the author's ordinary account into a model actor.
#
# Responsibilities:
#   - provision one stable, keyed Service actor for a local model object
#   - expose bounded F3DI, SPDX, attribution, and model-file metadata
#   - link the human-authored compatibility status to that model actor
#   - keep the internal actor out of ordinary local account discovery
#
# This file intentionally does not:
#   - accept arbitrary actor JSON from clients
#   - make model actors interactive login accounts
#   - claim that an ordinary Note is itself a Manyfold model actor

defmodule Pleroma.Web.ActivityPub.NativeModelActor do
  import Ecto.Changeset, only: [change: 2]

  alias Pleroma.Activity
  alias Pleroma.FollowingRelationship
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActorExtensions
  alias Pleroma.Web.ActivityPub.Builder
  alias Pleroma.Web.ActivityPub.Pipeline

  require Logger

  @f3di_context "http://purl.org/f3di/ns#"
  @spdx_context "http://spdx.org/rdf/terms#"
  @maximum_links 16
  @maximum_link_name_bytes 240

  @doc "Provisions a native model actor when the authenticated Worlds template is models."
  @spec maybe_provision(User.t(), map(), Activity.t()) :: {:ok, Activity.t()} | {:error, term()}
  def maybe_provision(%User{} = owner, params, %Activity{} = activity) when is_map(params) do
    cond do
      template(params) != "models" ->
        {:ok, activity}

      not local_creation_owner?(owner, activity) ->
        {:error, :invalid_native_creation_owner}

      true ->
        # Compatibility callers may already have committed their status. Keep
        # compensation for that legacy entry point, but never leave an actor
        # behind when its own preparation fails.
        case Repo.transaction(fn ->
               case provision(owner, activity) do
                 {:ok, prepared} -> prepared
                 {:error, reason} -> Repo.rollback(reason)
               end
             end) do
          {:ok, prepared} -> {:ok, prepared}
          {:error, reason} -> rollback_failed_publication(owner, activity, reason)
        end
    end
  end

  def maybe_provision(_owner, _params, %Activity{} = activity), do: {:ok, activity}

  @doc """
  Prepares a native model companion before timeline effects and delivery.

  The owner is private server metadata, not an object property accepted from
  the wire. An incoming model without that marker remains a remote object.
  Actor/link writes and their existing cache callbacks share the owning
  publication transaction; failure rolls back instead of publishing Delete.
  """
  @spec prepare_for_creation(Activity.t(), Object.t(), keyword()) ::
          {:ok, Object.t(), keyword()} | {:error, term()}
  def prepare_for_creation(%Activity{} = activity, %Object{} = object, meta) do
    cond do
      not model_object?(object) or not Keyword.has_key?(meta, :native_creation_owner) ->
        {:ok, object, meta}

      meta[:local] != true or
          not local_creation_owner?(meta[:native_creation_owner], activity) ->
        {:error, :invalid_native_creation_owner}

      true ->
        case provision(meta[:native_creation_owner], %{activity | object: object}) do
          {:ok, %{object: linked_object}} ->
            {:ok, linked_object, Keyword.put(meta, :object_data, linked_object.data)}

          {:error, reason} ->
            {:error, reason}
        end
    end
  end

  defp local_creation_owner?(%User{local: true, is_active: true} = owner, activity) do
    activity.local == true and activity.data["actor"] == owner.ap_id
  end

  defp local_creation_owner?(_owner, _activity), do: false

  @doc "Returns the stable local model actor linked from an authored model object."
  @spec actor_for_object(Object.t()) :: User.t() | nil
  def actor_for_object(%Object{data: %{"modelActor" => actor_id}}) when is_binary(actor_id),
    do: User.get_cached_by_ap_id(actor_id)

  def actor_for_object(_object), do: nil

  @doc "Publishes the linked model actor Delete after its compatibility status is removed."
  @spec maybe_delete(Object.t()) :: :ok
  def maybe_delete(%Object{} = object) do
    case actor_for_object(object) do
      %User{} = actor -> delete_actor(actor)
      _other -> :ok
    end
  end

  def maybe_delete(_object), do: :ok

  defp provision(owner, activity) do
    with %Object{} = object <- Object.normalize(activity, fetch: false),
         true <- model_object?(object),
         {:ok, actor} <- upsert_actor(owner, object),
         {:ok, linked_object} <- link_object(object, actor) do
      # The first response, stream and publisher must all see the same link.
      # The caller owns rollback, including any newly created service actor.
      {:ok, %{activity | object: linked_object}}
    else
      nil -> {:error, "The published model object could not be loaded"}
      false -> {:error, "The published object is not a 3D model"}
      {:error, reason} -> {:error, reason}
    end
  end

  defp upsert_actor(owner, object) do
    nickname = actor_nickname(object)
    actor_id = local_actor_id(nickname)

    case User.get_or_create_service_actor_by_ap_id(actor_id, nickname) do
      %User{} = actor -> update_actor(actor, owner, object)
      _other -> {:error, "The model actor could not be provisioned"}
    end
  end

  defp update_actor(actor, owner, object) do
    extensions = actor_extensions(owner, object)

    if ActorExtensions.valid?(extensions) do
      actor
      |> change(%{
        accepts_chat_messages: false,
        actor_extensions: extensions,
        actor_type: "Service",
        actor_types: ["Service"],
        bio: bounded_text(object.data["content"], 5_000),
        invisible: true,
        is_discoverable: object.data["discoverable"] == true,
        is_indexable: object.data["indexable"] == true,
        is_locked: false,
        name: bounded_text(object.data["name"] || "3D model", 100),
        raw_bio: bounded_text(object.data["content"], 5_000),
        uri: actor.ap_id
      })
      |> User.update_and_set_cache()
    else
      Logger.warning("Refused unsafe local 3D model actor extensions for #{object.data["id"]}")
      {:error, "The model metadata is not safe to publish as an actor"}
    end
  end

  defp link_object(object, actor) do
    object
    |> Object.change(%{data: Map.put(object.data, "modelActor", actor.ap_id)})
    |> Object.update_and_set_cache()
  end

  @doc """
  Publishes the actor Delete for a local Group before its local account data is purged.

  The public entry point is intentionally restricted to local Group actors. Callers
  must perform their own authorization before invoking it.
  """
  def delete_local_group_actor(%User{local: true, actor_type: "Group"} = actor) do
    delete_actor(actor)
  end

  def delete_local_group_actor(_actor), do: {:error, :not_a_local_group}

  defp delete_actor(actor) do
    followers = User.get_followers(actor)

    result =
      Pleroma.Repo.transaction(fn ->
        remove_followers(actor, followers)

        with {:ok, delete_data, _meta} <- Builder.delete(actor, actor.ap_id),
             {:ok, _delete, _meta} <-
               delete_data
               |> address_delete_to_followers(followers)
               |> Pipeline.common_pipeline(local: true) do
          :ok
        else
          error -> Pleroma.Repo.rollback(error)
        end
      end)

    case result do
      {:ok, :ok} ->
        :ok

      {:error, error} ->
        Logger.warning("Could not publish local native model actor Delete: #{inspect(error)}")
        {:error, error}
    end
  end

  # An accepted Follow is no longer a request, so sending Reject during actor
  # deletion is invalid and is rejected by Federails. Remove the local relation
  # before publishing Delete; the remote peer must apply the actor Tombstone to
  # its own relationship view.
  defp remove_followers(actor, followers) do
    Enum.each(followers, fn follower ->
      case FollowingRelationship.unfollow(follower, actor) do
        {:ok, _follower, _following} ->
          :ok

        {:ok, nil} ->
          :ok

        error ->
          Logger.warning("Could not remove a local 3D model actor follower before deletion",
            actor: actor.ap_id,
            follower: follower.ap_id,
            reason: inspect(error)
          )
      end
    end)
  end

  defp address_delete_to_followers(delete_data, followers) do
    follower_ids = followers |> Enum.map(& &1.ap_id) |> Enum.filter(&is_binary/1)

    Map.update(delete_data, "to", follower_ids, fn recipients ->
      Enum.uniq(List.wrap(recipients) ++ follower_ids)
    end)
  end

  defp actor_extensions(owner, object) do
    %{
      "@context" => %{"f3di" => @f3di_context, "spdx" => @spdx_context},
      "attachment" => model_links(object.data),
      "attributedTo" => %{
        "@id" => owner.ap_id,
        "f3di:concreteType" => "Creator",
        "name" => bounded_text(owner.name || owner.nickname, 100),
        "type" => owner.actor_type || "Person"
      },
      "content" => bounded_text(object.data["content"], 5_000),
      "f3di:concreteType" => "3DModel",
      "fileFormat" => bounded_text(object.data["fileFormat"], 128),
      "latestVersion" => safe_http_url(object.data["latestVersion"]),
      "resourceUrl" => safe_http_url(object.data["resourceUrl"]),
      "spdx:license" => bounded_license(object.data["spdx:license"]),
      "unfathomably:modelObject" => object.data["id"]
    }
    |> reject_empty_values()
  end

  defp model_links(data) do
    attachment_links =
      data
      |> Map.get("attachment", [])
      |> List.wrap()
      |> Enum.flat_map(&attachment_link/1)

    resource_link =
      case safe_http_url(data["resourceUrl"]) do
        nil -> []
        url -> [%{"href" => url, "name" => "Model file", "type" => "Link"}]
      end

    (attachment_links ++ resource_link)
    |> Enum.uniq_by(& &1["href"])
    |> Enum.take(@maximum_links)
  end

  defp attachment_link(%{} = attachment) do
    attachment
    |> attachment_urls()
    |> Enum.map(fn url ->
      %{
        "href" => url,
        "mediaType" => bounded_text(attachment["mediaType"], 128),
        "name" => bounded_text(attachment["name"] || "Model file", @maximum_link_name_bytes),
        "type" => "Link"
      }
      |> reject_empty_values()
    end)
  end

  defp attachment_link(_attachment), do: []

  defp attachment_urls(attachment) do
    attachment
    |> Map.get("url", attachment["href"])
    |> List.wrap()
    |> Enum.flat_map(fn
      url when is_binary(url) -> [url]
      %{"href" => url} when is_binary(url) -> [url]
      %{"url" => url} when is_binary(url) -> [url]
      _other -> []
    end)
    |> Enum.map(&safe_http_url/1)
    |> Enum.reject(&is_nil/1)
  end

  defp bounded_license(%{} = license) do
    identifier = license["spdx:licenseId"] || license["licenseId"]

    case bounded_text(identifier, 128) do
      nil -> nil
      identifier -> %{"spdx:licenseId" => identifier}
    end
  end

  defp bounded_license(identifier) when is_binary(identifier) do
    case bounded_text(identifier, 128) do
      nil -> nil
      identifier -> %{"spdx:licenseId" => identifier}
    end
  end

  defp bounded_license(_license), do: nil

  defp safe_http_url(url) when is_binary(url) and byte_size(url) <= 2_048 do
    case URI.parse(url) do
      %URI{scheme: scheme, host: host}
      when scheme in ["http", "https"] and is_binary(host) and host != "" ->
        url

      _other ->
        nil
    end
  end

  defp safe_http_url(_url), do: nil

  defp bounded_text(value, maximum_bytes) when is_binary(value) do
    value = String.trim(value)

    cond do
      value == "" -> nil
      byte_size(value) <= maximum_bytes -> value
      true -> value |> truncate_utf8(maximum_bytes) |> String.trim()
    end
  end

  defp bounded_text(_value, _maximum_bytes), do: nil

  defp truncate_utf8(value, maximum_bytes) do
    value
    |> String.graphemes()
    |> Enum.reduce_while({[], 0}, fn grapheme, {parts, size} ->
      next_size = size + byte_size(grapheme)

      if next_size <= maximum_bytes do
        {:cont, {[grapheme | parts], next_size}}
      else
        {:halt, {parts, size}}
      end
    end)
    |> elem(0)
    |> Enum.reverse()
    |> IO.iodata_to_binary()
  end

  defp reject_empty_values(map) do
    map
    |> Enum.reject(fn {_key, value} -> is_nil(value) or value == [] or value == %{} end)
    |> Map.new()
  end

  defp model_object?(%Object{data: data}) do
    data["f3di:concreteType"] == "3DModel" and data["f3di:compatibilityNote"] == true
  end

  defp actor_nickname(%Object{id: id}) do
    suffix = id |> to_string() |> String.replace(~r/[^A-Za-z0-9]/, "") |> String.downcase()
    "model_" <> suffix
  end

  defp local_actor_id(nickname) do
    Pleroma.Web.Endpoint.url()
    |> String.trim_trailing("/")
    |> Kernel.<>("/users/" <> nickname)
  end

  defp template(params), do: params["template"] || params[:template]

  defp rollback_failed_publication(owner, activity, reason) do
    case apply(Pleroma.Web.CommonAPI, :delete, [activity.id, owner]) do
      {:ok, _delete} ->
        {:error, reason}

      rollback_error ->
        Logger.error(
          "Could not roll back failed local 3D model actor publication: #{inspect(rollback_error)}"
        )

        {:error, reason}
    end
  end
end

# end of lib/pleroma/web/activity_pub/native_model_actor.ex
