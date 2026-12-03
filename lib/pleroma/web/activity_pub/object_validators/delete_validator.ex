# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: lib/pleroma/web/activity_pub/object_validators/delete_validator.ex
# Purpose: Validate deletion targets and their actual modification authority.
# Responsibilities: Separate account moderation from post and group moderation.
# This file does not execute deletions or grant authority from remote role flags.

defmodule Pleroma.Web.ActivityPub.ObjectValidators.DeleteValidator do
  use Ecto.Schema

  alias Pleroma.Activity
  alias Pleroma.Activity.Queries
  alias Pleroma.EctoType.ActivityPub.ObjectValidators
  alias Pleroma.GroupMembership
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.Addressing
  alias Pleroma.Web.ActivityPub.CustomObject
  alias Pleroma.Web.ActivityPub.GroupModerationAuthority
  alias Pleroma.Web.ActivityPub.ObjectValidators.CommonValidations

  import Ecto.Changeset
  import Ecto.Query

  @primary_key false

  embedded_schema do
    quote do
      unquote do
        import Elixir.Pleroma.Web.ActivityPub.ObjectValidators.CommonFields
        message_fields()
        activity_fields()
      end
    end

    field(:deleted_activity_id, ObjectValidators.ObjectID)
  end

  def cast_data(data) do
    %__MODULE__{}
    |> cast(data, __schema__(:fields))
  end

  def add_deleted_activity_id(cng) do
    object =
      cng
      |> get_field(:object)

    case get_create_by_object_ap_id(object) do
      %Activity{id: id} -> put_change(cng, :deleted_activity_id, id)
      _ -> cng
    end
  end

  @deletable_object_types ~w{
    Answer
    Article
    Audio
    ChatMessage
    Event
    Note
    Page
    Question
    Video
  }

  defp validate_data(cng) do
    cng
    |> validate_required([:id, :type, :actor, :to, :cc, :object])
    |> validate_inclusion(:type, ["Delete"])
    |> validate_delete_actor(:actor)
    |> validate_modification_rights()
    |> validate_delete_target()
    |> validate_custom_object_authority()
    |> add_deleted_activity_id()
  end

  def do_not_federate?(cng) do
    case cng |> get_field(:actor) |> User.get_cached_by_ap_id() do
      %User{local: false} -> true
      _ -> !CommonValidations.same_domain?(cng)
    end
  end

  def cast_and_validate(data) do
    data
    |> cast_data
    |> validate_data
  end

  def classify_target(target, options \\ [])

  def classify_target(%{"object" => object_id}, options), do: classify_target(object_id, options)

  def classify_target(%{"type" => "Tombstone", "id" => object_id}, options),
    do: classify_tombstone_target(object_id, options)

  def classify_target(%{"id" => object_id}, options), do: classify_target(object_id, options)

  def classify_target(object_id, options) when is_binary(object_id) do
    case User.get_cached_by_ap_id(object_id) do
      %User{} = user ->
        %{state: :user, object_id: object_id, user: user}

      _ ->
        classify_object_target(object_id, options)
    end
  end

  def classify_target(object_id, _options), do: %{state: :missing, object_id: object_id}

  defp classify_tombstone_target(object_id, options) when is_binary(object_id) do
    case classify_object_target(object_id, options) do
      %{state: :missing} -> %{state: :remote_tombstone, object_id: object_id}
      target -> target
    end
  end

  defp classify_tombstone_target(object_id, _options) do
    %{state: :missing, object_id: object_id}
  end

  defp classify_object_target(object_id, options) do
    case Object.get_cached_by_ap_id(object_id) do
      %Object{data: %{"type" => "Tombstone"}} = object ->
        case get_latest_delete_by_object_ap_id(object_id, options[:ignore_activity_id]) do
          %Activity{} = existing_delete ->
            %{
              state: :tombstone_duplicate,
              object_id: object_id,
              object: object,
              existing_delete: existing_delete
            }

          _ ->
            %{state: :live_object, object_id: object_id, object: object}
        end

      %Object{data: %{"type" => type}} = object when type in @deletable_object_types ->
        %{state: :live_object, object_id: object_id, object: object}

      %Object{} = object ->
        if CustomObject.custom_object?(object.data) do
          %{state: :live_object, object_id: object_id, object: object}
        else
          %{state: :invalid_type, object_id: object_id, object: object}
        end

      nil ->
        case get_create_by_object_ap_id(object_id) do
          %Activity{} = create_activity ->
            %{
              state: :pruned_object_with_create,
              object_id: object_id,
              create_activity: create_activity
            }

          _ ->
            %{state: :missing, object_id: object_id}
        end
    end
  end

  defp get_latest_delete_by_object_ap_id(object_id, ignored_activity_id) do
    query =
      Activity
      |> Queries.by_object_id(object_id)
      |> Queries.by_type("Delete")

    query =
      if ignored_activity_id do
        where(query, [activity], activity.id != ^ignored_activity_id)
      else
        query
      end

    query
    |> order_by([activity], desc: activity.id)
    |> limit(1)
    |> Repo.one()
  end

  defp get_create_by_object_ap_id(object_id) when is_binary(object_id) do
    Activity
    |> Queries.by_object_id(object_id)
    |> Queries.by_type("Create")
    |> order_by([activity], desc: activity.id)
    |> limit(1)
    |> Repo.one()
  end

  defp get_create_by_object_ap_id(_), do: nil

  defp validate_delete_target(cng) do
    params = cng.params || %{}

    delete_target =
      Map.get(params, "object", get_field(cng, :object))

    case classify_target(delete_target) do
      %{state: :missing} -> add_error(cng, :object, "can't find object")
      %{state: :invalid_type} -> add_error(cng, :object, "object not in allowed types")
      _ -> cng
    end
  end

  # Same-domain authority is a compatibility rule for legacy status objects.
  # Unknown vocabularies use the object's explicit authority fields instead;
  # otherwise one actor on a multi-user domain could delete another actor's
  # books, tickets, collections, or process objects.
  defp validate_custom_object_authority(cng) do
    actor = get_field(cng, :actor)

    with object_id when is_binary(object_id) <- object_id(get_field(cng, :object)),
         %Object{} = object <- Object.get_cached_by_ap_id(object_id),
         true <- CustomObject.custom_object?(object.data),
         false <- CustomObject.authorized?(object.data, actor, :delete) do
      add_error(cng, :actor, "is not an authority for this object")
    else
      _ -> cng
    end
  end

  defp object_id(value) when is_binary(value), do: value
  defp object_id(%{"id" => id}) when is_binary(id), do: id
  defp object_id(_value), do: nil

  defp validate_modification_rights(cng) do
    if local_group_manager_delete?(cng) do
      cng
    else
      privilege = delete_privilege(cng)

      validated =
        cng
        |> CommonValidations.validate_modification_rights(privilege)
        |> validate_known_delete_authority(privilege)

      if validated.errors != cng.errors and
           (remote_group_moderator_delete?(cng) or remote_video_channel_owner_delete?(cng)) do
        cng
      else
        validated
      end
    end
  end

  # Account and message moderation are independently configurable. Looking
  # only at the activity type would both reject authorized account removals
  # and let a message moderator remove accounts they do not control.
  defp delete_privilege(cng) do
    case classify_target(get_field(cng, :object)) do
      %{state: :user} -> :users_delete
      _ -> :messages_delete
    end
  end

  # A shared host is not proof that one account owns another account's post or
  # actor. Preserve the legacy same-domain fallback only when no author can be
  # recovered; group moderation and local privileges are checked separately.
  defp validate_known_delete_authority(cng, privilege) do
    actor = User.get_cached_by_ap_id(get_field(cng, :actor))

    if match?(%User{local: true}, actor) and User.privileged?(actor, privilege) do
      cng
    else
      case classify_target(get_field(cng, :object)) do
        %{state: :user, user: %User{} = user} ->
          require_delete_author(cng, user.ap_id)

        %{state: :live_object, object: %Object{data: data}} ->
          if CustomObject.custom_object?(data) do
            cng
          else
            require_delete_author(cng, data["actor"] || data["attributedTo"])
          end

        %{state: :pruned_object_with_create, create_activity: %Activity{data: data}} ->
          require_delete_author(cng, data["actor"])

        _ ->
          cng
      end
    end
  end

  defp require_delete_author(cng, author) do
    case ObjectValidators.ObjectID.cast(author) do
      {:ok, author_id} ->
        if author_id == get_field(cng, :actor) do
          cng
        else
          add_error(cng, :actor, "is not allowed to modify object")
        end

      _ ->
        cng
    end
  end

  # PeerTube gives a Video to its channel Group and lists the owning account in
  # that Group actor's attributedTo field. Require cached, exact same-origin
  # identities so this does not turn shared hosting into delete authority.
  defp remote_video_channel_owner_delete?(cng) do
    actor_id = get_field(cng, :actor)

    case {classify_target(get_field(cng, :object)), User.get_cached_by_ap_id(actor_id)} do
      {
        %{
          state: :live_object,
          object: %Object{
            data: %{
              "id" => video_id,
              "type" => "Video",
              "actor" => channel_id
            }
          }
        },
        %User{local: false} = owner
      }
      when is_binary(video_id) and is_binary(channel_id) ->
        case User.get_cached_by_ap_id(channel_id) do
          %User{local: false, actor_type: "Group", actor_extensions: extensions} = channel ->
            owner_ids =
              video_channel_delete_owner_ids(Map.get(extensions || %{}, "attributedTo"))

            owner.ap_id in owner_ids and
              same_actor_origin?(channel.ap_id, owner.ap_id) and
              same_actor_origin?(channel.ap_id, video_id)

          _ ->
            false
        end

      _ ->
        false
    end
  end

  defp video_channel_delete_owner_ids(value) when is_binary(value), do: [value]

  defp video_channel_delete_owner_ids(%{"id" => id}) when is_binary(id), do: [id]

  defp video_channel_delete_owner_ids(values) when is_list(values) do
    Enum.flat_map(values, &video_channel_delete_owner_ids/1)
  end

  defp video_channel_delete_owner_ids(_value), do: []

  defp same_actor_origin?(left, right) when is_binary(left) and is_binary(right) do
    left_uri = URI.parse(left)
    right_uri = URI.parse(right)

    left_uri.scheme in ["http", "https"] and left_uri.scheme == right_uri.scheme and
      is_binary(left_uri.host) and left_uri.host == right_uri.host and
      left_uri.port == right_uri.port
  end

  defp same_actor_origin?(_left, _right), do: false

  # A remote community can moderate a post from another instance only when the
  # post already names that community and its own moderator collection names
  # the actor. The incoming Delete's audience is not evidence of membership.
  defp remote_group_moderator_delete?(cng) do
    with actor_id when is_binary(actor_id) <- get_field(cng, :actor),
         %User{local: false} = actor <- User.get_cached_by_ap_id(actor_id),
         object_id when is_binary(object_id) <- get_field(cng, :object),
         %Object{data: %{"audience" => audience}} <- Object.get_cached_by_ap_id(object_id) do
      audience
      |> List.wrap()
      |> Enum.filter(&is_binary/1)
      |> Enum.take(4)
      |> Enum.any?(&GroupModerationAuthority.moderator?(&1, actor.ap_id))
    else
      _ -> false
    end
  end

  defp local_group_manager_delete?(cng) do
    with actor_id when is_binary(actor_id) <- get_field(cng, :actor),
         %User{local: true} = actor <- User.get_cached_by_ap_id(actor_id),
         object_id when is_binary(object_id) <- object_id(get_field(cng, :object)),
         %Object{data: data} <- Object.get_cached_by_ap_id(object_id) do
      data
      |> Addressing.addressed_group_ap_ids()
      |> Enum.any?(fn group_ap_id ->
        case User.get_cached_by_ap_id(group_ap_id) do
          %User{actor_type: "Group", local: true} = group ->
            GroupMembership.manager?(actor, group)

          _ ->
            false
        end
      end)
    else
      _ -> false
    end
  end

  defp validate_delete_actor(cng, field_name) do
    validate_change(cng, field_name, fn field_name, actor ->
      case User.get_cached_by_ap_id(actor) do
        %User{} -> []
        _ -> [{field_name, "can't find user"}]
      end
    end)
  end
end

# end of lib/pleroma/web/activity_pub/object_validators/delete_validator.ex
