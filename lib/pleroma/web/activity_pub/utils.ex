# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: utils.ex
# Shared ActivityPub construction and state helpers, not actor authorization.

# File: utils.ex
# Purpose: Share ActivityPub document, delivery and relationship utilities.
# Responsibilities: Preserve object audiences while adding local inbox hints.
# This file does not authenticate HTTP requests or own pipeline persistence.

defmodule Pleroma.Web.ActivityPub.Utils do
  alias Ecto.Changeset
  alias Ecto.UUID
  alias Pleroma.Activity
  alias Pleroma.Config
  alias Pleroma.EctoType.ActivityPub.ObjectValidators.ObjectID
  alias Pleroma.GroupMembership
  alias Pleroma.Maps
  alias Pleroma.Notification
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.ActivityPub.Addressing
  alias Pleroma.Web.ActivityPub.CustomObject
  alias Pleroma.Web.ActivityPub.ObjectValidators.CreateGenericValidator
  alias Pleroma.Web.ActivityPub.ObjectValidators.CustomObjectValidator
  alias Pleroma.Web.ActivityPub.Visibility
  alias Pleroma.Web.AdminAPI.AccountView
  alias Pleroma.Web.Endpoint
  alias Pleroma.Web.Router.Helpers

  import Ecto.Query
  import Pleroma.Web.Utils.Guards, only: [not_empty_string: 1]

  require Logger
  require Pleroma.Constants

  @supported_object_types [
    "Article",
    "Note",
    "Event",
    "Video",
    "Page",
    "Question",
    "Answer",
    "Audio",
    "Image"
  ]
  @strip_status_report_states ~w(closed resolved)
  @addressing_object_types @supported_object_types ++ ~w[Document Track]
  @supported_report_states ~w(open closed resolved)
  @valid_visibilities ~w(public unlisted private direct)

  def as_local_public, do: Endpoint.url() <> "/#Public"

  # Some implementations send the actor URI as the actor field, others send the entire actor object,
  # so figure out what the actor's URI is based on what we have.
  def get_ap_id(%{"id" => id}) when is_binary(id), do: id
  def get_ap_id(%{"href" => href}) when is_binary(href), do: href
  def get_ap_id(id) when is_binary(id), do: id
  def get_ap_id(_), do: nil

  def normalize_params(params) do
    Map.put(params, "actor", get_ap_id(params["actor"]))
  end

  @spec determine_explicit_mentions(map()) :: [any]
  def determine_explicit_mentions(%{"tag" => tag}) when is_list(tag) do
    Enum.flat_map(tag, fn
      %{"type" => "Mention", "href" => href} -> [href]
      _ -> []
    end)
  end

  def determine_explicit_mentions(%{"tag" => tag} = object) when is_map(tag) do
    object
    |> Map.put("tag", [tag])
    |> determine_explicit_mentions()
  end

  def determine_explicit_mentions(_), do: []

  @spec label_in_collection?(any(), any()) :: boolean()
  defp label_in_collection?(ap_id, coll) when is_binary(coll), do: ap_id == coll
  defp label_in_collection?(ap_id, coll) when is_list(coll), do: ap_id in coll
  defp label_in_collection?(_, _), do: false

  @spec label_in_message?(String.t(), map()) :: boolean()
  def label_in_message?(label, params),
    do:
      [params["to"], params["cc"], params["bto"], params["bcc"]]
      |> Enum.any?(&label_in_collection?(label, &1))

  @spec unaddressed_message?(map()) :: boolean()
  def unaddressed_message?(params),
    do:
      [params["to"], params["cc"], params["bto"], params["bcc"]]
      |> Enum.all?(fn
        nil -> true
        [] -> true
        _ -> false
      end)

  @spec recipient_in_message(User.t(), User.t(), map()) :: boolean()
  def recipient_in_message(%User{ap_id: ap_id} = recipient, %User{} = actor, params),
    do:
      label_in_message?(ap_id, params) || unaddressed_message?(params) ||
        follow_targets_recipient?(ap_id, params) || User.following?(recipient, actor) ||
        response_to_recipient_request?(ap_id, params) ||
        withdrawal_of_recipient_follow?(ap_id, actor.ap_id, params) ||
        reply_to_recipient_object?(ap_id, params) ||
        update_for_followed_group?(recipient, actor, params)

  # Some servers send a Follow to the personal inbox with `to` set only to
  # Public. Keep the exception tied to the authenticated inbox's intended user.
  defp follow_targets_recipient?(recipient_ap_id, %{"type" => "Follow", "object" => object}),
    do: get_ap_id(object) == recipient_ap_id

  defp follow_targets_recipient?(_recipient_ap_id, _params), do: false

  # A group can distribute an author's post, then let that author deliver its
  # edits directly. The reader follows the group, not necessarily the author.
  # Route only public Updates of an already-cached public object from its saved
  # author, using the saved group audience rather than a new audience claim.
  # Signature verification and pipeline authorization still apply afterwards.
  defp update_for_followed_group?(
         %User{} = recipient,
         %User{ap_id: actor_ap_id},
         %{"type" => "Update", "object" => reference} = params
       )
       when is_binary(actor_ap_id) do
    with object_id when is_binary(object_id) <- get_ap_id(reference),
         %Object{data: %{"actor" => ^actor_ap_id} = data} = object <-
           Object.normalize(object_id, fetch: false),
         true <- Visibility.is_public?(object) and Visibility.is_public?(params) do
      Enum.any?(List.wrap(data["audience"]), fn audience ->
        with group_id when is_binary(group_id) <- get_ap_id(audience),
             %User{actor_type: "Group", is_active: true} = group <-
               User.get_cached_by_ap_id(group_id) do
          User.following?(recipient, group)
        else
          _ -> false
        end
      end)
    else
      _ -> false
    end
  end

  defp update_for_followed_group?(_recipient, _actor, _params), do: false

  # PeerTube delivers Undo Follow to the followed actor's inbox but addresses
  # the envelope to Public and its own followers. The Follow target identifies
  # the recipient; this routing check does not replace pipeline authorization.
  # Resolve references only from local storage, never from an inbox-supplied URL.
  defp withdrawal_of_recipient_follow?(
         recipient_ap_id,
         actor_ap_id,
         %{"type" => "Undo", "object" => object}
       ) do
    case withdrawn_follow(object) do
      %{"type" => "Follow", "actor" => actor, "object" => target} ->
        get_ap_id(actor) == actor_ap_id and get_ap_id(target) == recipient_ap_id

      _ ->
        false
    end
  end

  defp withdrawal_of_recipient_follow?(_, _, _), do: false

  defp withdrawn_follow(%{"type" => "Follow"} = follow), do: follow

  defp withdrawn_follow(%{"id" => id} = reference) when not is_map_key(reference, "type"),
    do: withdrawn_follow(id)

  defp withdrawn_follow(id) when is_binary(id) do
    case Activity.get_by_ap_id(id) do
      %Activity{data: %{"type" => "Follow"} = follow} -> follow
      _ -> nil
    end
  end

  defp withdrawn_follow(_), do: nil

  defp response_to_recipient_request?(recipient_ap_id, %{"type" => type, "object" => object})
       when type in ["Accept", "Reject"] do
    embedded_request_actor_matches?(recipient_ap_id, object) ||
      stored_request_actor_matches?(recipient_ap_id, object)
  end

  defp response_to_recipient_request?(_, _), do: false

  defp reply_to_recipient_object?(
         recipient_ap_id,
         %{"type" => "Create", "object" => %{"inReplyTo" => in_reply_to}}
       )
       when is_binary(recipient_ap_id) and is_binary(in_reply_to) do
    with %Object{data: data} <- Object.normalize(in_reply_to, fetch: false) do
      get_ap_id(data["actor"]) == recipient_ap_id ||
        get_ap_id(data["attributedTo"]) == recipient_ap_id
    else
      _ -> false
    end
  end

  defp reply_to_recipient_object?(_, _), do: false

  defp embedded_request_actor_matches?(recipient_ap_id, %{"type" => type, "actor" => actor})
       when type in ["Follow", "Join"] do
    get_ap_id(actor) == recipient_ap_id
  end

  defp embedded_request_actor_matches?(_, _), do: false

  defp stored_request_actor_matches?(recipient_ap_id, object) do
    with object_id when is_binary(object_id) <- get_ap_id(object),
         %Activity{actor: ^recipient_ap_id, data: %{"type" => type}} <-
           Activity.get_by_ap_id(object_id) do
      type in ["Follow", "Join"]
    else
      _ -> false
    end
  end

  defp extract_list(target) when is_binary(target), do: [target]
  defp extract_list(lst) when is_list(lst), do: lst
  defp extract_list(_), do: []

  def maybe_splice_recipient(ap_id, params) do
    params = inherit_before_delivery_splice(params)

    need_splice? =
      !label_in_collection?(ap_id, params["to"]) &&
        !label_in_collection?(ap_id, params["cc"])

    if need_splice? do
      cc = [ap_id | extract_list(params["cc"])]

      params = Map.put(params, "cc", cc)

      case params["object"] do
        %{} = object ->
          if public_object_addressing?(object) do
            # The outer local recipient is a delivery hint. Public object
            # validation already handles that difference; do not advertise
            # the inbox recipient as an original object recipient.
            params
          else
            object_cc = Enum.uniq([ap_id | extract_list(object["cc"])])
            Maps.safe_put_in(params, ["object", "cc"], object_cc)
          end

        _ ->
          params
      end
    else
      params
    end
  end

  defp inherit_before_delivery_splice(
         %{"type" => type, "object" => %{"type" => object_type} = object} = activity
       )
       when type in ~w[Create Update] and object_type in @addressing_object_types do
    object = CreateGenericValidator.inherit_public_object_addressing(object, activity)
    Map.put(activity, "object", object)
  end

  defp inherit_before_delivery_splice(%{"type" => "Create", "object" => %{} = object} = activity) do
    has_audience? = Enum.any?(~w[to cc bto bcc audience], &Map.has_key?(object, &1))

    if CustomObject.custom_object?(object) and not has_audience? do
      object = CustomObjectValidator.inherit_missing_create_addressing(object, activity)
      Map.put(activity, "object", object)
    else
      activity
    end
  end

  defp inherit_before_delivery_splice(activity), do: activity

  defp public_object_addressing?(object) do
    [Pleroma.Constants.as_public(), "Public", "as:Public"]
    |> Enum.any?(fn recipient ->
      label_in_collection?(recipient, object["to"]) or
        label_in_collection?(recipient, object["cc"])
    end)
  end

  def make_json_ld_header(data \\ %{}) do
    context = Pleroma.Web.ActivityPub.JSONLDContext.outbound()

    # A default "und" language makes some JSON-LD processors compact scalar
    # content into contentMap. Only advertise a language when the object has one,
    # so peers that implement scalar content alone do not lose the post body.
    context =
      case get_language(data) do
        language when not_empty_string(language) -> context ++ [%{"@language" => language}]
        _ -> context
      end

    context =
      case data["translations"] do
        translations when is_list(translations) and translations != [] ->
          context ++ ["https://w3id.org/fep/22cd"]

        _ ->
          context
      end

    %{"@context" => context}
  end

  defp get_language(%{"language" => language}) when not_empty_string(language) do
    language
  end

  defp get_language(_), do: nil

  def make_date do
    DateTime.utc_now() |> DateTime.to_iso8601()
  end

  def generate_activity_id do
    generate_id("activities")
  end

  def generate_context_id do
    generate_id("contexts")
  end

  def generate_object_id do
    Helpers.o_status_url(Endpoint, :object, UUID.generate())
  end

  def generate_id(type) do
    "#{Endpoint.url()}/#{type}/#{UUID.generate()}"
  end

  def get_notified_from_object(%{"type" => type} = object) when type in @supported_object_types do
    fake_create_activity = %{
      "to" => object["to"],
      "cc" => object["cc"],
      "type" => "Create",
      "object" => object
    }

    get_notified_from_object(fake_create_activity)
  end

  def get_notified_from_object(object) do
    Notification.get_notified_from_activity(%Activity{data: object}, false)
  end

  def maybe_create_context(context), do: context || generate_id("contexts")

  @doc """
  Enqueues an activity for federation if it's local
  """
  @spec maybe_federate(any()) :: :ok | {:error, any()}
  def maybe_federate(%Activity{local: true, data: %{"type" => type}} = activity) do
    outgoing_blocks = Config.get([:activitypub, :outgoing_blocks])

    with true <- Pleroma.Federation.enabled?(),
         true <- type != "Block" || outgoing_blocks,
         false <- Visibility.is_local_public?(activity) do
      case Pleroma.Web.Federator.publish(activity) do
        :ok -> :ok
        {:ok, _job} -> :ok
        {:error, reason} -> {:error, {:federation_enqueue_failed, reason}}
        result -> {:error, {:invalid_federation_enqueue_result, result}}
      end
    else
      _not_federated -> :ok
    end
  end

  def maybe_federate(_), do: :ok

  @doc """
  Adds an id and a published data if they aren't there,
  also adds it to an included object
  """
  @spec lazy_put_activity_defaults(map(), boolean) :: map()
  def lazy_put_activity_defaults(map, fake? \\ false)

  def lazy_put_activity_defaults(map, true) do
    map
    |> Map.put_new("id", "pleroma:fakeid")
    |> Map.put_new_lazy("published", &make_date/0)
    |> Map.put_new("context", "pleroma:fakecontext")
    |> lazy_put_object_defaults(true)
  end

  def lazy_put_activity_defaults(map, _fake?) do
    context = maybe_create_context(map["context"])

    map
    |> Map.put_new_lazy("id", &generate_activity_id/0)
    |> Map.put_new_lazy("published", &make_date/0)
    |> Map.put_new("context", context)
    |> lazy_put_object_defaults(false)
  end

  # Adds an id and published date if they aren't there.
  #
  @spec lazy_put_object_defaults(map(), boolean()) :: map()
  defp lazy_put_object_defaults(%{"object" => map} = activity, true)
       when is_map(map) do
    object =
      map
      |> Map.put_new("id", "pleroma:fake_object_id")
      |> Map.put_new_lazy("published", &make_date/0)
      |> Map.put_new("context", activity["context"])
      |> Map.put_new("fake", true)

    %{activity | "object" => object}
  end

  defp lazy_put_object_defaults(%{"object" => map} = activity, _)
       when is_map(map) do
    object =
      map
      |> Map.put_new_lazy("id", &generate_object_id/0)
      |> Map.put_new_lazy("published", &make_date/0)
      |> Map.put_new("context", activity["context"])

    %{activity | "object" => object}
  end

  defp lazy_put_object_defaults(activity, _), do: activity

  @doc """
  Inserts a full object if it is contained in an activity.
  """
  def insert_full_object(%{"object" => %{"type" => type} = object_data} = map)
      when type in @supported_object_types do
    with {:ok, object} <- Object.create(object_data) do
      map = Map.put(map, "object", object.data["id"])

      {:ok, map, object}
    end
  end

  def insert_full_object(map), do: {:ok, map, nil}

  #### Like-related helpers

  @doc """
  Returns an existing like if a user already liked an object
  """
  @spec get_existing_like(String.t(), map()) :: Activity.t() | nil
  def get_existing_like(actor, %{data: %{"id" => id}}) do
    actor
    |> Activity.Queries.by_actor()
    |> Activity.Queries.by_object_id(id)
    |> Activity.Queries.by_type("Like")
    |> limit(1)
    |> Repo.one()
  end

  @doc """
  Returns like activities targeting an object
  """
  def get_object_likes(%{data: %{"id" => id}}) do
    id
    |> Activity.Queries.by_object_id()
    |> Activity.Queries.by_type("Like")
    |> Repo.all()
  end

  @spec make_like_data(User.t(), map(), String.t()) :: map()
  def make_like_data(
        %User{ap_id: ap_id} = actor,
        %{data: %{"actor" => object_actor_id, "id" => id}} = object,
        activity_id
      ) do
    object_actor = User.get_cached_by_ap_id(object_actor_id)

    to =
      if Visibility.is_public?(object) do
        [actor.follower_address, object.data["actor"]]
      else
        [object.data["actor"]]
      end
      |> ap_id_list()

    cc =
      (ap_id_list(object.data["to"]) ++ ap_id_list(object.data["cc"]))
      |> List.delete(actor.ap_id)
      |> List.delete(object_actor && object_actor.follower_address)

    %{
      "type" => "Like",
      "actor" => ap_id,
      "object" => id,
      "to" => to,
      "cc" => cc,
      "context" => object.data["context"]
    }
    |> Maps.put_if_present("id", activity_id)
  end

  defp ap_id_list(values) when is_list(values) do
    Enum.filter(values, &is_binary/1)
  end

  defp ap_id_list(value) when is_binary(value), do: [value]
  defp ap_id_list(_), do: []

  def make_emoji_reaction_data(user, object, emoji, activity_id) do
    make_like_data(user, object, activity_id)
    |> Map.put("type", "EmojiReact")
    |> Map.put("content", emoji)
  end

  @spec update_element_in_object(String.t(), list(any), Object.t(), integer() | nil) ::
          {:ok, Object.t()} | {:error, Ecto.Changeset.t()}
  def update_element_in_object(property, element, object, count \\ nil) do
    length =
      count ||
        length(element)

    data =
      Map.merge(
        object.data,
        %{"#{property}_count" => length, "#{property}s" => element}
      )

    object
    |> Changeset.change(data: data)
    |> Object.update_and_set_cache()
  end

  defp with_current_interaction_object(object, operation) do
    # Calculate list changes after the SQL row lock, not from a cached caller
    # snapshot. Keep the existing changeset error contract for deleted objects.
    case Object.with_locked_object(object, operation) do
      {:error, :object_deleted} ->
        {:error,
         object |> Changeset.change() |> Changeset.add_error(:data, "object has been deleted")}

      {:error, :object_not_found} ->
        {:error,
         object |> Changeset.change() |> Changeset.add_error(:data, "object no longer exists")}

      result ->
        result
    end
  end

  @spec add_emoji_reaction_to_object(Activity.t(), Object.t()) ::
          {:ok, Object.t()} | {:error, Ecto.Changeset.t()}

  def add_emoji_reaction_to_object(
        %Activity{data: %{"content" => _, "actor" => _}} = activity,
        object
      ) do
    with_current_interaction_object(object, &do_add_emoji_reaction_to_object(activity, &1))
  end

  defp do_add_emoji_reaction_to_object(
         %Activity{data: %{"content" => emoji, "actor" => actor}} = activity,
         object
       ) do
    reactions = get_cached_emoji_reactions(object)
    emoji = Pleroma.Emoji.maybe_strip_name(emoji)
    url = maybe_emoji_url(emoji, activity)

    new_reactions =
      case Enum.find_index(reactions, fn [candidate, _, candidate_url] ->
             if is_nil(candidate_url) do
               emoji == candidate
             else
               url == candidate_url
             end
           end) do
        nil ->
          reactions ++ [[emoji, [actor], url]]

        index ->
          List.update_at(
            reactions,
            index,
            fn [emoji, users, url] -> [emoji, Enum.uniq([actor | users]), url] end
          )
      end

    count = emoji_count(new_reactions)

    update_element_in_object("reaction", new_reactions, object, count)
  end

  defp maybe_emoji_url(
         name,
         %Activity{
           data: %{
             "tag" => [
               %{"type" => "Emoji", "name" => name, "icon" => %{"url" => url}}
             ]
           }
         }
       ),
       do: url

  defp maybe_emoji_url(_, _), do: nil

  def emoji_count(reactions_list) do
    Enum.reduce(reactions_list, 0, fn [_, users, _], acc -> acc + length(users) end)
  end

  def remove_emoji_reaction_from_object(
        %Activity{data: %{"content" => _, "actor" => _}} = activity,
        object
      ) do
    with_current_interaction_object(object, &do_remove_emoji_reaction_from_object(activity, &1))
  end

  defp do_remove_emoji_reaction_from_object(
         %Activity{data: %{"content" => emoji, "actor" => actor}} = activity,
         object
       ) do
    emoji = Pleroma.Emoji.maybe_strip_name(emoji)
    reactions = get_cached_emoji_reactions(object)
    url = maybe_emoji_url(emoji, activity)

    new_reactions =
      case Enum.find_index(reactions, fn [candidate, _, candidate_url] ->
             if is_nil(candidate_url) do
               emoji == candidate
             else
               url == candidate_url
             end
           end) do
        nil ->
          reactions

        index ->
          List.update_at(
            reactions,
            index,
            fn [emoji, users, url] -> [emoji, List.delete(users, actor), url] end
          )
          |> Enum.reject(fn [_, users, _] -> Enum.empty?(users) end)
      end

    count = emoji_count(new_reactions)
    update_element_in_object("reaction", new_reactions, object, count)
  end

  def get_cached_emoji_reactions(object) do
    Object.get_emoji_reactions(object)
  end

  @spec add_like_to_object(Activity.t(), Object.t()) ::
          {:ok, Object.t()} | {:error, Ecto.Changeset.t()}
  def add_like_to_object(%Activity{data: %{"actor" => actor}}, object) do
    with_current_interaction_object(object, fn current ->
      [actor | fetch_likes(current)]
      |> Enum.uniq()
      |> update_likes_in_object(current)
    end)
  end

  @spec remove_like_from_object(Activity.t(), Object.t()) ::
          {:ok, Object.t()} | {:error, Ecto.Changeset.t()}
  def remove_like_from_object(%Activity{data: %{"actor" => actor}}, object) do
    with_current_interaction_object(object, fn current ->
      current
      |> fetch_likes()
      |> List.delete(actor)
      |> update_likes_in_object(current)
    end)
  end

  defp update_likes_in_object(likes, object) do
    update_element_in_object("like", likes, object)
  end

  defp fetch_likes(object) do
    if is_list(object.data["likes"]) do
      object.data["likes"]
    else
      []
    end
  end

  def add_participation_to_object(%Activity{data: %{"actor" => actor}}, object) do
    with_current_interaction_object(object, fn current ->
      [actor | fetch_participations(current)]
      |> Enum.uniq()
      |> update_participations_in_object(current)
    end)
  end

  def remove_participation_from_object(%Activity{data: %{"actor" => actor}}, object) do
    with_current_interaction_object(object, fn current ->
      List.delete(fetch_participations(current), actor)
      |> update_participations_in_object(current)
    end)
  end

  defp update_participations_in_object(participations, object) do
    update_element_in_object("participation", participations, object)
  end

  def update_participation_request_count_in_object(object) do
    params = %{
      type: "Join",
      object: object.data["id"],
      state: "pending"
    }

    count =
      []
      |> ActivityPub.fetch_activities_query(params)
      |> Repo.aggregate(:count)

    data = Map.put(object.data, "participation_request_count", count)

    object
    |> Changeset.change(data: data)
    |> Object.update_and_set_cache()
  end

  defp fetch_participations(object) do
    if is_list(object.data["participations"]) do
      object.data["participations"]
    else
      []
    end
  end

  #### Follow-related helpers

  @doc """
  Updates a follow activity's state (for locked accounts).
  """
  @spec update_follow_state_for_all(Activity.t(), String.t()) :: {:ok, Activity | nil}
  def update_follow_state_for_all(
        %Activity{data: %{"actor" => actor, "object" => object}} = activity,
        state
      ) do
    "Follow"
    |> Activity.Queries.by_type()
    |> Activity.Queries.by_actor(actor)
    |> Activity.Queries.by_object_id(object)
    |> where(fragment("data->>'state' = 'pending'") or fragment("data->>'state' = 'accept'"))
    |> update(set: [data: fragment("jsonb_set(data, '{state}', ?)", ^state)])
    |> Repo.update_all([])

    activity = Activity.get_by_id(activity.id)

    {:ok, activity}
  end

  def update_follow_state(
        %Activity{} = activity,
        state
      ) do
    new_data = Map.put(activity.data, "state", state)
    changeset = Changeset.change(activity, data: new_data)

    with {:ok, activity} <- Repo.update(changeset) do
      {:ok, activity}
    end
  end

  @doc """
  Makes a follow activity data for the given follower and followed
  """
  def make_follow_data(
        %User{ap_id: follower_id},
        %User{ap_id: followed_id} = _followed,
        activity_id
      ) do
    %{
      "type" => "Follow",
      "actor" => follower_id,
      "to" => [followed_id],
      "cc" => [Pleroma.Constants.as_public()],
      "object" => followed_id,
      "state" => "pending"
    }
    |> Maps.put_if_present("id", activity_id)
  end

  def fetch_latest_follow(%User{ap_id: follower_id}, %User{ap_id: followed_id}) do
    "Follow"
    |> Activity.Queries.by_type()
    |> where(actor: ^follower_id)
    # this is to use the index
    |> Activity.Queries.by_object_id(followed_id)
    |> order_by([activity], fragment("? desc nulls last", activity.id))
    |> limit(1)
    |> Repo.one()
  end

  def fetch_latest_undo(%User{ap_id: ap_id}) do
    "Undo"
    |> Activity.Queries.by_type()
    |> where(actor: ^ap_id)
    |> order_by([activity], fragment("? desc nulls last", activity.id))
    |> limit(1)
    |> Repo.one()
  end

  def get_latest_reaction(internal_activity_id, %{ap_id: ap_id}, emoji) do
    %{data: %{"object" => object_ap_id}} = Activity.get_by_id(internal_activity_id)
    emoji = Pleroma.Emoji.maybe_quote(emoji)

    "EmojiReact"
    |> Activity.Queries.by_type()
    |> where(actor: ^ap_id)
    |> custom_emoji_discriminator(emoji)
    |> Activity.Queries.by_object_id(object_ap_id)
    |> order_by([activity], fragment("? desc nulls last", activity.id))
    |> limit(1)
    |> Repo.one()
  end

  def get_existing_emoji_reaction(actor, %{data: %{"id" => object_ap_id}}, emoji) do
    emoji = Pleroma.Emoji.maybe_quote(emoji)

    "EmojiReact"
    |> Activity.Queries.by_type()
    |> where(actor: ^actor)
    |> custom_emoji_discriminator(emoji)
    |> Activity.Queries.by_object_id(object_ap_id)
    |> order_by([activity], fragment("? desc nulls last", activity.id))
    |> limit(1)
    |> Repo.one()
  end

  defp custom_emoji_discriminator(query, emoji) do
    if String.contains?(emoji, "@") do
      stripped = Pleroma.Emoji.maybe_strip_name(emoji)
      [name, domain] = String.split(stripped, "@")
      domain_pattern = "%/" <> domain <> "/%"
      emoji_pattern = Pleroma.Emoji.maybe_quote(name)

      query
      |> where([activity], fragment("?->>'content' = ?
        AND EXISTS (
          SELECT FROM jsonb_array_elements(?->'tag') elem
          WHERE elem->>'id' ILIKE ?
        )", activity.data, ^emoji_pattern, activity.data, ^domain_pattern))
    else
      query
      |> where([activity], fragment("?->>'content' = ?", activity.data, ^emoji))
    end
  end

  #### Announce-related helpers

  @doc """
  Returns an existing announce activity if the notice has already been announced
  """
  @spec get_existing_announce(String.t(), map()) :: Activity.t() | nil
  def get_existing_announce(actor, object, except_id \\ nil)

  def get_existing_announce(actor, %{data: %{"id" => ap_id}}, except_id) do
    "Announce"
    |> Activity.Queries.by_type()
    |> where(actor: ^actor)
    # this is to use the index
    |> Activity.Queries.by_object_id(ap_id)
    |> exclude_announce_id(except_id)
    # Legacy group delivery paths could store more than one Announce envelope
    # for the same actor and object. Callers only need one matching activity.
    |> order_by([activity], desc: activity.inserted_at, desc: activity.id)
    |> limit(1)
    |> Repo.one()
  end

  defp exclude_announce_id(query, nil), do: query
  defp exclude_announce_id(query, id), do: where(query, [activity], activity.id != ^id)

  @doc """
  Make announce activity data for the given actor and object
  """
  # for relayed messages, we only want to send to subscribers
  def make_announce_data(
        %User{ap_id: ap_id} = user,
        %Object{data: %{"id" => id}} = object,
        activity_id,
        false
      ) do
    %{
      "type" => "Announce",
      "actor" => ap_id,
      "object" => id,
      "to" => [user.follower_address],
      "cc" => [],
      "context" => object.data["context"]
    }
    |> Maps.put_if_present("id", activity_id)
  end

  def make_announce_data(
        %User{ap_id: ap_id} = user,
        %Object{data: %{"id" => id}} = object,
        activity_id,
        true
      ) do
    %{
      "type" => "Announce",
      "actor" => ap_id,
      "object" => id,
      "to" => [user.follower_address, object.data["actor"]],
      "cc" => [Pleroma.Constants.as_public()],
      "context" => object.data["context"]
    }
    |> Maps.put_if_present("id", activity_id)
  end

  def make_undo_data(
        %User{ap_id: actor, follower_address: follower_address},
        %Activity{
          data: %{"id" => undone_activity_id, "context" => context},
          actor: undone_activity_actor
        },
        activity_id \\ nil
      ) do
    %{
      "type" => "Undo",
      "actor" => actor,
      "object" => undone_activity_id,
      "to" => [follower_address, undone_activity_actor],
      "cc" => [Pleroma.Constants.as_public()],
      "context" => context
    }
    |> Maps.put_if_present("id", activity_id)
  end

  @spec add_announce_to_object(Activity.t(), Object.t()) ::
          {:ok, Object.t()} | {:error, Ecto.Changeset.t()}
  def add_announce_to_object(
        %Activity{data: %{"actor" => actor}},
        object
      ) do
    unless actor |> User.get_cached_by_ap_id() |> User.invisible?() do
      with_current_interaction_object(object, fn current ->
        announcements = Enum.uniq([actor | take_announcements(current)])
        update_element_in_object("announcement", announcements, current)
      end)
    else
      {:ok, object}
    end
  end

  def add_announce_to_object(_, object), do: {:ok, object}

  @spec remove_announce_from_object(Activity.t(), Object.t()) ::
          {:ok, Object.t()} | {:error, Ecto.Changeset.t()}
  def remove_announce_from_object(%Activity{data: %{"actor" => actor}}, object) do
    with_current_interaction_object(object, fn current ->
      announcements = List.delete(take_announcements(current), actor)
      update_element_in_object("announcement", announcements, current)
    end)
  end

  defp take_announcements(%{data: %{"announcements" => announcements}} = _)
       when is_list(announcements),
       do: announcements

  defp take_announcements(_), do: []

  #### Unfollow-related helpers

  def make_unfollow_data(follower, followed, follow_activity, activity_id) do
    %{
      "type" => "Undo",
      "actor" => follower.ap_id,
      "to" => [followed.ap_id],
      "object" => follow_activity.data
    }
    |> Maps.put_if_present("id", activity_id)
  end

  #### Block-related helpers
  @spec fetch_latest_block(User.t(), User.t()) :: Activity.t() | nil
  def fetch_latest_block(%User{ap_id: blocker_id}, %User{ap_id: blocked_id}) do
    "Block"
    |> Activity.Queries.by_type()
    |> where(actor: ^blocker_id)
    # this is to use the index
    |> Activity.Queries.by_object_id(blocked_id)
    |> order_by([activity], fragment("? desc nulls last", activity.id))
    |> limit(1)
    |> Repo.one()
  end

  def make_block_data(blocker, blocked, activity_id) do
    %{
      "type" => "Block",
      "actor" => blocker.ap_id,
      "to" => [blocked.ap_id],
      "object" => blocked.ap_id
    }
    |> Maps.put_if_present("id", activity_id)
  end

  #### Create-related helpers

  def make_create_data(params, additional) do
    published = params.published || make_date()

    %{
      "type" => "Create",
      "to" => params.to |> Enum.uniq(),
      "actor" => params.actor.ap_id,
      "object" => params.object,
      "published" => published,
      "context" => params.context
    }
    |> Map.merge(additional)
  end

  #### Listen-related helpers
  def make_listen_data(params, additional) do
    published = params.published || make_date()

    %{
      "type" => "Listen",
      "to" => params.to |> Enum.uniq(),
      "actor" => params.actor.ap_id,
      "object" => params.object,
      "published" => published,
      "context" => params.context
    }
    |> Map.merge(additional)
  end

  #### Flag-related helpers
  @spec make_flag_data(map(), map()) :: map()
  def make_flag_data(
        %{actor: actor, context: context, content: content} = params,
        additional
      ) do
    %{
      "type" => "Flag",
      "actor" => actor.ap_id,
      "content" => content,
      "object" => build_flag_object(params),
      "context" => context,
      "state" => "open",
      "rules" => Map.get(params, :rules, nil)
    }
    |> Map.merge(additional)
    |> Pleroma.Web.ActivityPub.ReportAudience.scope(params)
  end

  def make_flag_data(_, _), do: %{}

  defp build_flag_object(%{account: account, statuses: statuses}) do
    [account.ap_id | build_flag_object(%{statuses: statuses})]
  end

  defp build_flag_object(%{statuses: statuses}) do
    Enum.map(statuses || [], &build_flag_object/1)
  end

  defp build_flag_object(%Activity{} = activity) do
    object = Object.normalize(activity, fetch: false)

    # Do not allow people to report Creates. Instead, report the Object that is Created.
    if activity.data["type"] != "Create" do
      build_flag_object_with_actor_and_id(
        object,
        User.get_by_ap_id(activity.data["actor"]),
        activity.data["id"]
      )
    else
      build_flag_object(object)
    end
  end

  defp build_flag_object(%Object{} = object) do
    actor =
      object.data
      |> CustomObject.authorities()
      |> Enum.find_value(&User.get_by_ap_id/1)

    build_flag_object_with_actor_and_id(object, actor, object.data["id"])
  end

  defp build_flag_object(act) when is_map(act) or is_binary(act) do
    id =
      case act do
        act when is_map(act) -> act["id"]
        act when is_binary(act) -> act
      end

    case Activity.get_by_ap_id_with_object(id) do
      %Activity{object: object} = _ ->
        build_flag_object(object)

      nil ->
        case Object.get_by_ap_id(id) do
          %Object{} = object -> build_flag_object(object)
          _ -> %{"id" => id, "deleted" => true}
        end
    end
  end

  defp build_flag_object(_), do: []

  defp build_flag_object_with_actor_and_id(%Object{data: data}, %User{} = actor, id) do
    %{
      "type" => "Note",
      "id" => id,
      "content" => data["content"],
      "published" => data["published"],
      "actor" =>
        AccountView.render(
          "show.json",
          %{user: actor, skip_visibility_check: true}
        )
    }
  end

  defp build_flag_object_with_actor_and_id(%Object{data: data}, _actor, id) do
    %{
      "type" => data["type"] || "Object",
      "id" => id,
      "content" => data["content"],
      "published" => data["published"]
    }
  end

  #### Report-related helpers
  def get_reports(params, page, page_size) do
    params =
      params
      |> Map.put(:type, "Flag")
      |> Map.put(:skip_preload, true)
      |> Map.put(:preload_report_notes, true)
      |> Map.put(:total, true)
      |> Map.put(:limit, page_size)
      |> Map.put(:offset, (page - 1) * page_size)

    ActivityPub.fetch_activities([], params, :offset)
  end

  defp maybe_strip_report_status(data, state) do
    with true <- Config.get([:instance, :report_strip_status]),
         true <- state in @strip_status_report_states,
         {:ok, stripped_activity} = strip_report_status_data(%Activity{data: data}) do
      data |> Map.put("object", stripped_activity.data["object"])
    else
      _ -> data
    end
  end

  def update_report_state(%Activity{} = activity, state) when state in @supported_report_states do
    new_data =
      activity.data
      |> Map.put("state", state)
      |> maybe_strip_report_status(state)

    activity
    |> Changeset.change(data: new_data)
    |> Repo.update()
  end

  def update_report_state(activity_ids, state) when state in @supported_report_states do
    activities_num = length(activity_ids)

    from(a in Activity, where: a.id in ^activity_ids)
    |> update(set: [data: fragment("jsonb_set(data, '{state}', ?)", ^state)])
    |> Repo.update_all([])
    |> case do
      {^activities_num, _} -> :ok
      _ -> {:error, activity_ids}
    end
  end

  def update_report_state(_, _), do: {:error, "Unsupported state"}

  def assign_report_to_account(%Activity{} = activity, nil = _account) do
    new_data = Map.delete(activity.data, "assigned_account")

    activity
    |> Changeset.change(data: new_data)
    |> Repo.update()
  end

  def assign_report_to_account(%Activity{} = activity, account) do
    new_data = Map.put(activity.data, "assigned_account", account)

    activity
    |> Changeset.change(data: new_data)
    |> Repo.update()
  end

  def assign_report_to_account(activity_ids, account) do
    activities_num = length(activity_ids)

    from(a in Activity, where: a.id in ^activity_ids)
    |> update(set: [data: fragment("jsonb_set(data, '{assigned_account}', ?)", ^account)])
    |> Repo.update_all([])
    |> case do
      {^activities_num, _} -> :ok
      _ -> {:error, activity_ids}
    end
  end

  def strip_report_status_data(%Activity{} = activity) do
    with {:ok, new_data} <- strip_report_status_data(activity.data) do
      {:ok, %{activity | data: new_data}}
    end
  end

  def strip_report_status_data(data) do
    [actor | reported_activities] = data["object"]

    stripped_activities =
      Enum.reduce(reported_activities, [], fn act, acc ->
        case ObjectID.cast(act) do
          {:ok, act} -> [act | acc]
          _ -> acc
        end
      end)

    new_data = put_in(data, ["object"], [actor | Enum.reverse(stripped_activities)])

    {:ok, new_data}
  end

  def get_anonymized_reporter do
    with true <- Config.get([:activitypub, :anonymize_reporter]),
         nickname when is_binary(nickname) <-
           Config.get([:activitypub, :anonymize_reporter_local_nickname]),
         %User{ap_id: ap_id, local: true} <- User.get_cached_by_nickname(nickname) do
      ap_id
    else
      _ -> nil
    end
  end

  def maybe_anonymize_reporter(%Activity{data: data} = activity) do
    new_data = maybe_anonymize_reporter(data)
    %Activity{activity | actor: new_data["actor"], data: new_data}
  end

  def maybe_anonymize_reporter(activity) do
    ap_id = get_anonymized_reporter()

    if is_binary(ap_id) do
      Map.put(activity, "actor", ap_id)
    else
      activity
    end
  end

  def update_activity_visibility(activity, visibility) when visibility in @valid_visibilities do
    [to, cc, recipients] =
      activity
      |> get_updated_targets(visibility)
      |> Enum.map(&Enum.uniq/1)

    object_data =
      activity.object.data
      |> Map.put("to", to)
      |> Map.put("cc", cc)

    {:ok, object} =
      activity.object
      |> Object.change(%{data: object_data})
      |> Object.update_and_set_cache()

    activity_data =
      activity.data
      |> Map.put("to", to)
      |> Map.put("cc", cc)

    activity
    |> Map.put(:object, object)
    |> Activity.change(%{data: activity_data, recipients: recipients})
    |> Repo.update()
  end

  def update_activity_visibility(_, _), do: {:error, "Unsupported visibility"}

  defp get_updated_targets(
         %Activity{data: %{"to" => to} = data, recipients: recipients},
         visibility
       ) do
    cc = Map.get(data, "cc", [])
    follower_address = User.get_cached_by_ap_id(data["actor"]).follower_address
    public = Pleroma.Constants.as_public()

    case visibility do
      "public" ->
        to = [public | List.delete(to, follower_address)]
        cc = [follower_address | List.delete(cc, public)]
        recipients = [public | recipients]
        [to, cc, recipients]

      "private" ->
        to = [follower_address | List.delete(to, public)]
        cc = List.delete(cc, public)
        recipients = List.delete(recipients, public)
        [to, cc, recipients]

      "unlisted" ->
        to = [follower_address | List.delete(to, public)]
        cc = [public | List.delete(cc, follower_address)]
        recipients = recipients ++ [follower_address, public]
        [to, cc, recipients]

      _ ->
        [to, cc, recipients]
    end
  end

  def get_existing_votes(actor, %{data: %{"id" => id}}) do
    actor
    |> Activity.Queries.by_actor()
    |> Activity.Queries.by_type("Create")
    |> Activity.with_preloaded_object()
    |> where([a, object: o], fragment("(?)->>'inReplyTo' = ?", o.data, ^to_string(id)))
    |> where([a, object: o], fragment("(?)->>'type' = 'Answer'", o.data))
    |> Repo.all()
  end

  def get_existing_join(actor, id) do
    actor
    |> Activity.Queries.by_actor()
    |> Activity.Queries.by_object_id(id)
    |> Activity.Queries.by_type("Join")
    |> order_by([activity], fragment("? desc nulls last", activity.id))
    |> limit(1)
    |> Repo.one()
  end

  def update_join_state(
        %Activity{} = activity,
        state
      ) do
    new_data = Map.put(activity.data, "state", state)
    changeset = Changeset.change(activity, data: new_data)

    with {:ok, activity} <- Repo.update(changeset) do
      {:ok, activity}
    end
  end

  def maybe_handle_group_posts(%Activity{} = activity) do
    if Visibility.is_public?(activity) do
      poster = User.get_cached_by_ap_id(activity.actor)

      activity.data
      |> Addressing.addressed_group_ap_ids()
      |> Enum.reject(&(&1 == activity.actor))
      |> User.get_all_by_ap_id()
      |> Enum.filter(fn user ->
        group_mention_allowed?(user, poster)
      end)
      |> Enum.each(fn group ->
        Pleroma.Web.CommonAPI.repeat(activity.id, group)
      end)
    end

    :ok
  end

  @doc """
  Announces a local public Update from every addressed local group.

  Group-owned Creates already pass through `maybe_handle_group_posts/1`, which
  makes the group repeat the new object to its remote followers. An Update
  cannot reuse that repeat because stricter event and forum servers need the
  revised Activity itself before they will replace their native object state.
  Embedding the Update in a fresh group Announce preserves the editor as the
  update actor while letting the group deliver the authorized revision.
  """
  def maybe_handle_group_updates(%Activity{data: %{"type" => "Update"}} = activity) do
    if Visibility.is_public?(activity) do
      poster = User.get_cached_by_ap_id(activity.actor)

      activity.data
      |> Addressing.destination_group_ap_ids()
      |> Enum.reject(&(&1 == activity.actor))
      |> User.get_all_by_ap_id()
      |> Enum.filter(fn group -> group_mention_allowed?(group, poster) end)
      |> Enum.each(fn group ->
        case Pleroma.Web.ActivityPub.GroupUpdateFanout.fan_out(group, activity) do
          :ok ->
            :ok

          {:error, reason} ->
            Logger.warning("Group Update fanout failed for #{group.ap_id}: #{inspect(reason)}")
        end
      end)
    end

    :ok
  end

  def maybe_handle_group_updates(%Activity{}), do: :ok

  @doc """
  Associates an already-cached public object with a remote group that announces it.

  Forum software can deliver the author's Create before the category actor's
  Announce. Recording that later assertion on the object and its existing
  Create envelopes makes group discovery deterministic without changing the
  author or widening non-public content.
  """
  def reconcile_remote_group_announce(
        %Activity{} = announce,
        %Object{} = object,
        %User{actor_type: "Group", local: false, ap_id: group_ap_id}
      )
      when is_binary(group_ap_id) do
    if Visibility.is_public?(announce) and Visibility.is_public?(object) do
      group_ap_ids =
        object.data
        |> Addressing.addressed_group_ap_ids()
        |> Kernel.++([group_ap_id])
        |> Enum.uniq()

      object_data = put_late_group_context(object.data, group_ap_ids)

      with {:ok, object} <- maybe_update_group_object(object, object_data),
           :ok <- update_existing_create_group_context(object.data["id"], group_ap_ids) do
        {:ok, object}
      end
    else
      {:ok, object}
    end
  end

  def reconcile_remote_group_announce(_announce, %Object{} = object, _group),
    do: {:ok, object}

  defp put_late_group_context(data, group_ap_ids) do
    existing_audience = Map.get(data, "audience")
    data = Addressing.put_addressed_groups(data, group_ap_ids)

    case existing_audience do
      nil -> data
      audience -> Map.put(data, "audience", Enum.uniq(List.wrap(audience) ++ group_ap_ids))
    end
  end

  defp maybe_update_group_object(%Object{data: data} = object, data), do: {:ok, object}

  defp maybe_update_group_object(%Object{} = object, data) do
    object
    |> Changeset.change(data: data)
    |> Object.update_and_set_cache()
  end

  defp update_existing_create_group_context(object_id, group_ap_ids)
       when is_binary(object_id) do
    object_id
    |> Activity.get_all_create_by_object_ap_id()
    |> Enum.reduce_while(:ok, fn activity, :ok ->
      data = put_late_group_context(activity.data, group_ap_ids)
      recipients = Enum.uniq(List.wrap(activity.recipients) ++ group_ap_ids)

      if data == activity.data and recipients == activity.recipients do
        {:cont, :ok}
      else
        activity
        |> Activity.change(%{data: data, recipients: recipients})
        |> Repo.update()
        |> case do
          {:ok, _activity} -> {:cont, :ok}
          {:error, reason} -> {:halt, {:error, reason}}
        end
      end
    end)
  end

  defp update_existing_create_group_context(_object_id, _group_ap_ids), do: :ok

  def maybe_handle_group_deletes(
        %Activity{local: true, data: %{"type" => "Delete", "object" => object_id}} = activity
      )
      when is_binary(object_id) do
    with :ok <- undo_group_announces_for_object(object_id) do
      activity.data
      |> Addressing.addressed_group_ap_ids()
      |> User.get_all_by_ap_id()
      |> Enum.filter(&match?(%User{actor_type: "Group", local: true}, &1))
      |> Enum.reduce_while(:ok, fn group, :ok ->
        case announce_group_delete(group, activity) do
          :ok -> {:cont, :ok}
          {:error, _reason} = error -> {:halt, error}
        end
      end)
    end
  end

  def maybe_handle_group_deletes(%Activity{data: %{"type" => "Delete", "object" => object_id}})
      when is_binary(object_id) do
    undo_group_announces_for_object(object_id)
  end

  def maybe_handle_group_deletes(%Activity{}), do: :ok

  defp announce_group_delete(%User{} = group, %Activity{} = activity) do
    with {:ok, announce, _meta} <-
           Pleroma.Web.ActivityPub.Builder.announce(group, activity, public: true),
         announce <- Map.put(announce, "audience", group.ap_id) do
      case get_existing_announce(group.ap_id, activity) do
        %Activity{} = existing ->
          if group_announce_matches?(existing, announce) do
            normalize_group_delivery_result(Pleroma.Web.Federator.publish(existing))
          else
            {:error, :group_announce_id_collision}
          end

        nil ->
          case Pleroma.Web.ActivityPub.Pipeline.common_pipeline(announce, local: true) do
            {:ok, _announce, _meta} -> :ok
            {:error, reason} -> {:error, {:group_delete_announce_failed, reason}}
            result -> {:error, {:invalid_group_delete_announce_result, result}}
          end
      end
    end
  end

  defp group_announce_matches?(%Activity{data: stored}, expected) do
    Enum.all?(["id", "type", "actor", "object"], fn key -> stored[key] == expected[key] end)
  end

  defp normalize_group_delivery_result(:ok), do: :ok
  defp normalize_group_delivery_result({:ok, _job}), do: :ok

  defp normalize_group_delivery_result({:error, reason}),
    do: {:error, {:group_announce_enqueue_failed, reason}}

  defp normalize_group_delivery_result(result),
    do: {:error, {:invalid_group_announce_enqueue_result, result}}

  defp undo_group_announces_for_object(object_id) do
    "Announce"
    |> Activity.Queries.by_type()
    |> Activity.Queries.by_object_id(object_id)
    |> Repo.all()
    |> Enum.reduce_while(:ok, fn announce, :ok ->
      case undo_local_group_announce(announce) do
        :ok -> {:cont, :ok}
        {:error, _reason} = error -> {:halt, error}
      end
    end)
  end

  defp undo_local_group_announce(%Activity{actor: actor} = announce) do
    with %User{actor_type: "Group", local: true} = group <- User.get_cached_by_ap_id(actor),
         {:ok, undo, _} <- Pleroma.Web.ActivityPub.Builder.undo(group, announce),
         {:ok, _, _} <- Pleroma.Web.ActivityPub.Pipeline.common_pipeline(undo, local: true) do
      :ok
    else
      nil -> :ok
      %User{} -> :ok
      {:error, reason} -> {:error, {:group_announce_undo_failed, reason}}
      result -> {:error, {:invalid_group_announce_undo_result, result}}
    end
  end

  defp group_mention_allowed?(
         %User{actor_type: "Group", local: true, is_locked: is_locked} = group,
         %User{} = poster
       ) do
    relationship = GroupMembership.relationship(poster, group)

    not User.blocks?(group, poster) and
      (not is_locked or Map.get(relationship, :member, false))
  end

  defp group_mention_allowed?(_group, _poster), do: false
end

# end of utils.ex

# end of utils.ex
