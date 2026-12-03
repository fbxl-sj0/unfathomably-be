# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: fetcher.ex, Unfathomably remote ActivityPub document resolution.
# Validates fetched document identity and origin before ingestion. HTTP address
# validation, TLS verification and per-hop signing remain transport concerns.
defmodule Pleroma.Object.Fetcher do
  defmodule PrefetchedObject do
    @moduledoc false

    @enforce_keys [:requested_id, :data]
    defstruct [:requested_id, :data]

    @opaque t :: %__MODULE__{requested_id: String.t(), data: map()}
  end

  alias Pleroma.ATProto.BridgyCompat
  alias Pleroma.Config
  alias Pleroma.Helpers.UriHelper
  alias Pleroma.HTTP.ActivityPubDocument
  alias Pleroma.HTTP.BoundedLookup
  alias Pleroma.HTTP.DocumentBudget
  alias Pleroma.HTTP.RemoteDocument, as: HTTP
  alias Pleroma.Instances
  alias Pleroma.Maps
  alias Pleroma.Nostr.MostrCompat
  alias Pleroma.Object
  alias Pleroma.Object.Containment
  alias Pleroma.Signature
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.CustomObject
  alias Pleroma.Web.ActivityPub.IncomingActivity
  alias Pleroma.Web.ActivityPub.InternalFetchActor
  alias Pleroma.Web.ActivityPub.MRF
  alias Pleroma.Web.ActivityPub.ObjectValidator
  alias Pleroma.Web.ActivityPub.Pipeline
  alias Pleroma.Web.ActivityPub.Relay
  alias Pleroma.Web.ActivityPub.RemoteReplies
  alias Pleroma.Web.ActivityPub.Visibility
  alias Pleroma.Web.Federation.Churn
  alias Pleroma.Web.Federator

  require Logger
  require Pleroma.Constants

  @activity_types ~w(Accept Add Announce Block Create Delete Dislike EmojiReact Flag Follow Join Leave Like Listen Lock Move Reject Remove Undo Update)
  @collection_types ~w(Collection OrderedCollection CollectionPage OrderedCollectionPage)
  @max_canonical_html_bytes 1_048_576
  @max_remote_object_bytes 16_777_216
  @max_canonical_url_bytes 2048
  # A stale public Update reference may require one additional origin read.
  @stale_update_reference_types ["Article", "Note"]
  @stale_update_lookup_timeout :timer.seconds(3)
  # DNS outages must use the short burst-suppression TTL, not the one-hour
  # refusal cache used for confirmed unsafe destinations and containment.
  @remote_fetch_failure_ttl :timer.seconds(15)
  @deterministic_fetch_failure_ttl :timer.hours(1)
  @deterministic_fetch_failures [
    :collection_origin_mismatch,
    :final_response_origin_mismatch,
    :object_identifier_mismatch,
    :object_origin_mismatch,
    :prefetched_object_id_mismatch,
    :document_resolution_limit,
    :document_resolution_loop,
    :document_request_limit,
    :document_body_limit,
    :invalid_address,
    :private_network_address,
    "Object containment failed."
  ]
  @cachex Config.get([:cachex, :provider], Cachex)
  # Existing objects arrive here without their enclosing Update activity.
  # Reconstructing that envelope lets activity-shaped MRF policies apply the
  # same media, visibility, and moderation rules used for inbox delivery.
  defp filter_reinjected_object(%{"actor" => actor} = object) when is_binary(actor) do
    update =
      object
      |> Map.take(["to", "cc", "bto", "bcc"])
      |> Map.merge(%{"type" => "Update", "actor" => actor, "object" => object})

    with {:ok, %{"object" => %{} = filtered_object}} <- MRF.filter(update) do
      {:ok, filtered_object}
    end
  end

  defp filter_reinjected_object(object), do: MRF.filter(object)

  @spec reinject_object(struct(), map()) :: {:ok, Object.t()} | {:error, any()}
  defp reinject_object(%Object{data: %{}} = object, new_data) do
    Logger.debug("Reinjecting object #{UriHelper.log_safe_url(new_data["id"])}")

    with {:ok, new_data, _} <-
           ObjectValidator.validate(new_data,
             local: false,
             fetched_from: object.data["id"]
           ),
         {:ok, new_data} <- filter_reinjected_object(new_data),
         {:ok, new_object, _} <-
           Object.Updater.do_update_and_invalidate_cache(
             object,
             new_data,
             _touch_changeset? = true
           ) do
      {:ok, new_object}
    else
      e ->
        Logger.error("Error while processing object: #{inspect(e)}")
        {:error, e}
    end
  end

  defp reinject_object(_, new_data) do
    meta =
      if CustomObject.direct_resource?(new_data) do
        [local: false, fetched_from: new_data["id"], do_not_federate: true]
      else
        [local: false]
      end

    with {:ok, object, _} <- Pipeline.common_pipeline(new_data, meta) do
      {:ok, object}
    else
      e -> e
    end
  end

  def refetch_object(%Object{data: %{"id" => id} = original_data} = object) do
    case fetch_native_bridge_object(id) do
      {:ok, %Object{} = native_object} ->
        {:ok, native_object}

      result when result in [:miss, :not_applicable] ->
        with {:local, false} <- {:local, Object.local?(object)},
             {:ok, new_data} <- fetch_and_contain_remote_object_from_id(id),
             {:id, true} <- {:id, new_data["id"] == id},
             {:actor, true} <-
               {:actor, object_fetch_actor(new_data) == object_fetch_actor(original_data)},
             {:ok, object} <- reinject_object(object, new_data) do
          {:ok, object}
        else
          {:local, true} -> {:ok, object}
          e -> {:error, e}
        end

      {:error, reason} ->
        {:error, reason}
    end
  end

  @typep fetcher_errors ::
           :error | :reject | :allowed_depth | :fetch | :containment | :transmogrifier

  @transient_transport_errors [
    :closed,
    :connect_timeout,
    :econnrefused,
    :ehostunreach,
    :enetunreach,
    :enotconn,
    :nxdomain,
    :recv_body_timeout,
    :recv_chunk_timeout,
    :recv_response_timeout,
    :unresolvable_address,
    :timeout
  ]

  # Note: will create a Create activity, which we need internally at the moment.
  @spec fetch_object_from_id(String.t(), list()) ::
          {:ok, Object.t()} | {fetcher_errors(), any()} | Pipeline.errors()
  def fetch_object_from_id(id, options \\ []) do
    case fetch_native_bridge_object(id) do
      {:ok, %Object{} = object} ->
        {:ok, object}

      result when result in [:miss, :not_applicable] ->
        id
        |> cached_fetch_object_from_id(options)
        |> normalize_remote_rate_limit()

      {:error, reason} ->
        {:error, reason}
    end
  end

  # Cachex Courier runs one fallback for concurrent misses in production. A
  # short failure entry prevents one unavailable peer object from producing a
  # burst of identical HTTP requests and warning lines. Successful objects are
  # never retained here because pruning must make an object immediately
  # fetchable again rather than briefly resurrecting the deleted database row.
  # Prefetched objects are caller-specific and therefore bypass this cache.
  defp cached_fetch_object_from_id(id, options) do
    if Keyword.has_key?(options, :prefetched_object) do
      do_fetch_object_from_id(id, options)
    else
      fetch_with_failure_cache(id, options)
    end
  end

  defp fetch_with_failure_cache(id, options) do
    cache_options = Enum.sort_by(options, &elem(&1, 0))
    cache_key = {:remote_object_fetch, id, cache_options}

    case fetch_cached_result(cache_key, fn _key -> captured_remote_fetch(id, options) end) do
      {status, {:remote_fetch_exception, kind, reason, stacktrace}}
      when status in [:ok, :commit, :ignore] ->
        :erlang.raise(kind, reason, stacktrace)

      {status, result} when status in [:ok, :commit, :ignore] ->
        result

      _ ->
        do_fetch_object_from_id(id, options)
    end
  end

  # Cache outages may bypass caching; ingestion failures must not run twice.
  # Carry exceptions through Courier without caching them, then re-raise outside
  # cache recovery with the original failure and stacktrace.
  defp captured_remote_fetch(id, options) do
    id
    |> do_fetch_object_from_id(options)
    |> cache_fetch_result()
  rescue
    error -> {:ignore, {:remote_fetch_exception, :error, error, __STACKTRACE__}}
  catch
    kind, reason -> {:ignore, {:remote_fetch_exception, kind, reason, __STACKTRACE__}}
  end

  defp fetch_cached_result(cache_key, fallback) do
    @cachex.fetch(:object_cache, cache_key, fallback)
  rescue
    _error -> {:error, :remote_fetch_cache_unavailable}
  catch
    _kind, _reason -> {:error, :remote_fetch_cache_unavailable}
  end

  defp cache_fetch_result({:ok, %Object{}} = result), do: {:ignore, result}

  defp cache_fetch_result({:error, {:http, code}} = result)
       when code == 429 or code in 500..599,
       do: {:commit, result, expire: @remote_fetch_failure_ttl}

  defp cache_fetch_result({:error, {:http, 421}} = result),
    do: {:commit, result, expire: @deterministic_fetch_failure_ttl}

  defp cache_fetch_result({:error, error} = result)
       when error in @deterministic_fetch_failures,
       do: {:commit, result, expire: @deterministic_fetch_failure_ttl}

  defp cache_fetch_result({:error, error} = result) when error in @transient_transport_errors,
    do: {:commit, result, expire: @remote_fetch_failure_ttl}

  defp cache_fetch_result({:error, {:goaway, _code, _reason}} = result),
    do: {:commit, result, expire: @remote_fetch_failure_ttl}

  defp cache_fetch_result(result), do: {:ignore, result}

  @doc """
  Resolves an object action target, including a bounded HTML canonical hint.

  Some alternate frontends publish their own URL in federated reactions while
  advertising the source ActivityPub object through `rel=canonical`. The hint
  is never ingested directly: its target must pass the normal remote object
  fetch, containment, identifier, actor-origin, validation, and MRF checks.
  """
  @spec resolve_object_reference(String.t(), list()) ::
          {:ok, Object.t()} | {fetcher_errors(), any()} | Pipeline.errors()
  def resolve_object_reference(id, options \\ [])

  def resolve_object_reference(id, options) when is_binary(id) do
    fetch_object_from_id(id, Keyword.put(options, :resolve_html_canonical, true))
  end

  def resolve_object_reference(_id, _options), do: {:error, "id must be a string"}

  defp do_fetch_object_from_id(id, options) do
    {prefetched_object, options} = Keyword.pop(options, :prefetched_object)
    {resolve_html_canonical?, options} = Keyword.pop(options, :resolve_html_canonical, false)

    with {_, nil} <- {:fetch_object, Object.get_cached_by_ap_id(id)},
         {_, true} <- {:allowed_depth, Federator.allowed_thread_distance?(options[:depth])},
         {_, {:ok, data}} <- {:fetch, fetch_object_data(id, prefetched_object)},
         data <- RemoteReplies.maybe_inline_reply_ids(data, options),
         {_, nil} <- {:normalize, Object.normalize(data, fetch: false)},
         params <- prepare_activity_params(data),
         {_, :ok} <- {:containment, contain_fetched_data(id, data, params)},
         {_, {:ok, activity}} <-
           {:transmogrifier, ingest_fetched_reference(id, data, params, options)},
         {_, _data, %Object{} = object} <-
           {:object, data, Object.normalize(activity, fetch: false)} do
      {:ok, object}
    else
      {:allowed_depth, false} ->
        {:error, :allowed_depth}

      {:containment, _} ->
        {:error, "Object containment failed."}

      {:transmogrifier, {:error, {:reject, e}}} ->
        Logger.info(
          "Rejected #{UriHelper.log_safe_url(id)} while fetching: #{UriHelper.log_safe_text(e)}"
        )

        {:reject, e}

      {:transmogrifier, {:reject, e}} ->
        Logger.info(
          "Rejected #{UriHelper.log_safe_url(id)} while fetching: #{UriHelper.log_safe_text(e)}"
        )

        {:reject, e}

      {:transmogrifier, {:error, {:persist, {:error, %Ecto.Changeset{} = changeset}}} = error} ->
        maybe_return_existing_object(id, changeset, {:transmogrifier, error})

      {:transmogrifier, {:canonical_target, %Object{} = target}} ->
        {:ok, target}

      {:transmogrifier, _} = e ->
        {:error, e}

      {:object, data, nil} ->
        reinject_object(%Object{}, data)

      {:normalize, object = %Object{}} ->
        {:ok, object}

      {:fetch_object, %Object{} = object} ->
        {:ok, object}

      {:fetch, {:error, {:content_type, _content_type} = error}}
      when resolve_html_canonical? ->
        resolve_html_canonical_object(id, options, error)

      {:fetch, {:error, {:canonical_object_redirect, canonical_id}}} ->
        if options[:canonical_redirect_resolved] do
          {:error, :object_origin_mismatch}
        else
          fetch_object_from_id(
            canonical_id,
            Keyword.put(options, :canonical_redirect_resolved, true)
          )
        end

      # Admission from an existing cooldown did not contact the peer.
      # Preserve the public 429 result at the entry point without treating
      # this as another upstream response or starting a new object timer.
      {:fetch, {:error, :cached_remote_rate_limit} = result} ->
        result

      {:fetch, {:error, error}} ->
        log_fetch_error(id, {:error, error})
        {:error, error}

      e ->
        log_fetch_error(id, e)
        {:error, e}
    end
  end

  # Reply-thread discovery must inspect a remote object before its ancestors
  # can be stored in order. Recheck containment here and require an ID-bound
  # fetch result so a raw map or caller-controlled option cannot bypass the
  # canonical HTTP fetch and identifier checks.
  defp fetch_object_data(
         id,
         %PrefetchedObject{requested_id: id, data: %{} = prefetched_data}
       ) do
    case Containment.contain_origin_from_id(id, prefetched_data) do
      :ok -> {:ok, prefetched_data}
      error -> {:error, error}
    end
  end

  defp fetch_object_data(_id, %PrefetchedObject{}),
    do: {:error, :prefetched_object_id_mismatch}

  defp fetch_object_data(id, _prefetched_data) when is_binary(id),
    do: fetch_remote_object(id, false)

  defp fetch_object_data(id, _prefetched_data), do: fetch_and_contain_remote_object_from_id(id)

  defp maybe_return_existing_object(id, changeset, error) do
    with true <- object_unique_ap_id_error?(changeset),
         %Object{} = object <- Object.get_by_ap_id(id) do
      Object.set_cache(object)
    else
      _ -> {:error, error}
    end
  end

  defp object_unique_ap_id_error?(%Ecto.Changeset{} = changeset) do
    Enum.any?(changeset.errors, fn
      {:ap_id, {_message, opts}} ->
        Keyword.get(opts, :constraint_name) == "objects_unique_apid_index" or
          Keyword.get(opts, :constraint) == :unique

      _ ->
        false
    end)
  end

  defp prepare_activity_params(%{"type" => type} = data) when type in @activity_types, do: data

  defp prepare_activity_params(data) do
    actor = object_fetch_actor(data)
    object = put_object_fetch_actor(data, actor)

    %{
      "type" => "Create",
      "actor" => actor,
      "object" => object
    }
    |> Maps.put_if_present("to", data["to"])
    |> Maps.put_if_present("cc", data["cc"])
    |> Maps.put_if_present("bto", data["bto"])
    |> Maps.put_if_present("bcc", data["bcc"])
  end

  defp contain_fetched_data(id, data, _params) do
    if CustomObject.direct_resource?(data) do
      Containment.contain_origin_from_id(id, data)
    else
      Containment.contain_origin(id, prepare_activity_params(data))
    end
  end

  defp ingest_fetched_data(id, data, params, options) do
    options = Keyword.put(options, :fetched_from, id)

    if CustomObject.direct_resource?(data) do
      IncomingActivity.handle_resource(data, options)
    else
      # A fetched status has an object ID but no enclosing activity ID. Only
      # the synthetic Create from this fetch may use a generated local ID.
      # A remote Create must still supply its own identifier and audience.
      params =
        if params["type"] == "Create" and not Map.has_key?(params, "id") and
             CustomObject.custom_object?(data) do
          Map.put(params, "id", Pleroma.Web.ActivityPub.Utils.generate_activity_id())
        else
          params
        end

      IncomingActivity.handle(params, options)
    end
  end

  defp ingest_fetched_reference(id, data, params, options) do
    case ingest_fetched_data(id, data, params, options) do
      {:error,
       {:validate,
        {:error,
         %Ecto.Changeset{
           errors: [object: {"Unknown or stale object can't be updated", _}]
         }}}} = rejected ->
        case fetch_stale_update_target(id, data, options) do
          {:ok, %Object{} = target} -> {:canonical_target, target}
          _ -> rejected
        end

      result ->
        result
    end
  end

  # The rejected Update is still invalid. Use its target as a reference only
  # when the wrapper and embedded post are public and share the author's
  # origin. Read the canonical post from that origin and ingest it normally.
  defp fetch_stale_update_target(
         id,
         %{
           "id" => id,
           "type" => "Update",
           "actor" => actor,
           "object" => %{"id" => target, "type" => object_type} = embedded
         } = update,
         options
       )
       when is_binary(actor) and is_binary(target) and target != id and
              object_type in @stale_update_reference_types do
    with ^actor <- object_fetch_actor(embedded),
         true <- Containment.same_origin?(id, target) and Containment.same_origin?(id, actor),
         true <- Visibility.is_public?(update) and Visibility.is_public?(embedded),
         {:ok,
          {:ok,
           %PrefetchedObject{data: %{"id" => ^target, "type" => ^object_type} = data} = proof}} <-
           BoundedLookup.run(
             fn -> fetch_prefetched_remote_object_from_id(target) end,
             @stale_update_lookup_timeout
           ),
         ^actor <- object_fetch_actor(data),
         true <- Visibility.is_public?(data),
         {:ok, %Object{data: %{"id" => ^target, "type" => ^object_type} = stored} = post} <-
           do_fetch_object_from_id(target, Keyword.put(options, :prefetched_object, proof)),
         ^actor <- object_fetch_actor(stored),
         true <- Visibility.is_public?(stored) do
      {:ok, post}
    end
  end

  defp fetch_stale_update_target(_id, _update, _options), do: :unavailable

  defp object_fetch_actor(%{"actor" => actor}) when is_binary(actor), do: actor

  defp object_fetch_actor(%{"actor" => %{"id" => actor}}) when is_binary(actor), do: actor

  defp object_fetch_actor(%{"actor" => actors}) when is_list(actors),
    do: actor_from_attributions(actors)

  defp object_fetch_actor(%{"attributedTo" => actor}) when is_binary(actor), do: actor

  defp object_fetch_actor(%{"attributedTo" => %{"id" => actor}}) when is_binary(actor), do: actor

  defp object_fetch_actor(%{"attributedTo" => attributions}) when is_list(attributions),
    do: actor_from_attributions(attributions)

  defp object_fetch_actor(data), do: Containment.get_actor(data)

  defp actor_from_attributions(attributions) do
    actor_from_attributions(attributions, ["Group"]) ||
      actor_from_attributions(attributions, ["Person", "Service", "Application"]) ||
      first_attribution_id(attributions)
  end

  defp actor_from_attributions(attributions, types) do
    Enum.find_value(attributions, fn
      %{"id" => id, "type" => type} when is_binary(id) ->
        if type in types, do: id

      _ ->
        nil
    end)
  end

  defp first_attribution_id(attributions) do
    Enum.find_value(attributions, fn
      id when is_binary(id) -> id
      %{"id" => id} when is_binary(id) -> id
      _ -> nil
    end)
  end

  defp put_object_fetch_actor(data, actor) when is_binary(actor) do
    data
    |> Map.put("actor", actor)
    |> Map.put("attributedTo", actor)
  end

  defp put_object_fetch_actor(data, _actor), do: data

  defp log_fetch_error(id, {:error, {:http, code}}) when code in [401, 403, 404, 410] do
    Logger.debug(
      "Remote object #{UriHelper.log_safe_url(id)} returned HTTP #{code} while fetching"
    )
  end

  defp log_fetch_error(id, {:error, error}) when error in @transient_transport_errors do
    Logger.debug(
      "Transient error while fetching #{UriHelper.log_safe_url(id)}: #{UriHelper.log_safe_text(error)}"
    )
  end

  defp log_fetch_error(id, {:error, {:http, code}}) do
    Logger.warning(
      "Remote object #{UriHelper.log_safe_url(id)} returned HTTP #{code} while fetching"
    )
  end

  defp log_fetch_error(id, {:error, :not_found}) do
    Logger.info("Remote object #{UriHelper.log_safe_url(id)} was not found while fetching")
  end

  defp log_fetch_error(id, {:error, :forbidden}) do
    Logger.info("Remote object #{UriHelper.log_safe_url(id)} refused access while fetching")
  end

  defp log_fetch_error(id, e) do
    case Churn.mark_deactivated_actor(e, id) do
      {:ok, actor_id} ->
        Logger.info(
          "Remote actor #{actor_id} is deactivated; marked local user inactive while fetching #{id}"
        )

      :noop ->
        Logger.warning(
          "Error while fetching #{UriHelper.log_safe_url(id)}: #{UriHelper.log_safe_text(e)}"
        )
    end
  end

  defp make_signature(id, date, actor) do
    uri = URI.parse(id)

    signature =
      actor
      |> Signature.sign(%{
        "(request-target)": "get #{request_target(uri)}",
        host: signature_host(uri),
        date: date
      })

    {"signature", signature}
  end

  defp request_target(%URI{path: path, query: query}) do
    path =
      case path do
        path when path in [nil, ""] -> "/"
        path -> path
      end

    case query do
      nil -> path
      query -> "#{path}?#{query}"
    end
  end

  defp signature_host(%URI{host: host, port: port, scheme: scheme}) do
    if port == URI.default_port(scheme) do
      host
    else
      "#{host}:#{port}"
    end
  end

  defp sign_fetch(headers, id, date, actor) do
    if Config.get([:activitypub, :sign_object_fetches]) do
      [make_signature(id, date, actor) | headers]
    else
      headers
    end
  end

  defp signed_fetch_options do
    actor =
      if Config.get([:activitypub, :sign_object_fetches]),
        do: InternalFetchActor.get_actor(),
        else: nil

    signed_fetch_options(actor)
  end

  defp signed_fetch_options(actor, budget \\ nil) do
    [
      document_budget: budget,
      pool: :federation,
      public_only: true,
      signer: {__MODULE__, :resign_fetch_request, [actor]},
      adapter: [max_body: @max_remote_object_bytes]
    ]
  end

  @doc false
  def resign_fetch_request(%Tesla.Env{} = env, nil), do: {:ok, env}

  def resign_fetch_request(%Tesla.Env{} = env, %User{} = actor) do
    date = Signature.signed_date()

    case make_signature(env.url, date, actor) do
      {"signature", signature} when is_binary(signature) ->
        headers =
          env.headers
          |> Enum.reject(fn {key, _value} ->
            String.downcase(to_string(key)) in ["signature", "signature-input", "date", "host"]
          end)

        {:ok, %{env | headers: [{"signature", signature}, {"date", date} | headers]}}

      _ ->
        {:error, :signature_failed}
    end
  end

  defp maybe_date_fetch(headers, date) do
    if Config.get([:activitypub, :sign_object_fetches]) do
      [{"date", date} | headers]
    else
      headers
    end
  end

  def fetch_and_contain_remote_object_from_id(id)

  def fetch_and_contain_remote_object_from_id(%{"id" => id}),
    do: fetch_and_contain_remote_object_from_id(id)

  def fetch_and_contain_remote_object_from_id(id) when is_binary(id) do
    id
    |> fetch_remote_object_document()
    |> normalize_remote_rate_limit()
  end

  def fetch_and_contain_remote_object_from_id(_id),
    do: {:error, "id must be a string"}

  @doc false
  def fetch_remote_object_document(id) when is_binary(id), do: fetch_remote_object(id, false)

  @doc false
  def fetch_remote_actor_document(id) when is_binary(id), do: fetch_remote_object(id, true)

  def fetch_remote_actor_document(id), do: fetch_and_contain_remote_object_from_id(id)

  defp fetch_remote_object(id, actor?) do
    case fetch_native_bridge_object(id) do
      {:ok, %Object{data: data}} -> {:ok, data}
      result when result in [:miss, :not_applicable] -> fetch_activitypub_object(id, actor?)
      {:error, reason} -> {:error, reason}
    end
  end

  @doc """
  Fetches and contains a remote object for one subsequent internal ingestion.

  The returned value is bound to the requested identifier. It deliberately is
  not a boolean `skip_checks` option: callers cannot pass arbitrary decoded
  input through the prefetched path, and ingestion still repeats containment.
  """
  @spec fetch_prefetched_remote_object_from_id(String.t()) ::
          {:ok, PrefetchedObject.t()} | {:error, any()}
  def fetch_prefetched_remote_object_from_id(id) when is_binary(id) do
    with {:ok, %{} = data} <- fetch_and_contain_remote_object_from_id(id) do
      {:ok, %PrefetchedObject{requested_id: id, data: data}}
    end
  end

  def fetch_prefetched_remote_object_from_id(_id),
    do: {:error, "id must be a string"}

  @spec prefetched_object_data(PrefetchedObject.t()) :: {:ok, map()} | {:error, :invalid}
  def prefetched_object_data(%PrefetchedObject{data: %{} = data}), do: {:ok, data}
  def prefetched_object_data(_prefetched_object), do: {:error, :invalid}

  defp fetch_activitypub_object(id, actor?) do
    if Pleroma.Federation.enabled?() do
      do_fetch_activitypub_object(id, actor?)
    else
      {:error, :federation_disabled}
    end
  end

  defp do_fetch_activitypub_object(id, actor?) do
    Logger.debug("Fetching object #{UriHelper.log_safe_url(id)} via AP")

    with {:scheme, true} <- {:scheme, String.starts_with?(id, "http")},
         {:mrf, true} <- {:mrf, MRF.id_filter(id)},
         {:dormant, false} <- {:dormant, Instances.dormant?(id)},
         {:ok, body, final_url} <- get_object(id, actor?),
         {:ok, data} <- safe_json_decode(body),
         :ok <- contain_final_response_origin(id, final_url, data),
         :ok <- contain_fetched_identifier(id, final_url, data),
         :ok <- contain_response_object_origin(id, final_url, data) do
      if not Instances.reachable?(id) do
        Instances.set_reachable(id)
      end

      {:ok, data}
    else
      {:scheme, _} ->
        {:error, "Unsupported URI scheme"}

      {:dormant, true} ->
        {:error, :unreachable_host}

      {:mrf, false} ->
        {:error, {:reject, "Filtered by id"}}

      {:error, {:dns_absence, host, :fresh}} when actor? ->
        maybe_record_transient_fetch_failure(host, :unresolvable_address)
        {:error, :unresolvable_address}

      {:error, e} ->
        maybe_record_transient_fetch_failure(id, e)
        {:error, e}

      e ->
        {:error, e}
    end
  end

  def fetch_and_contain_remote_collection_from_id(id) do
    id
    |> fetch_remote_collection_document()
    |> normalize_remote_rate_limit()
  end

  @doc false
  def fetch_remote_collection_document(id) when is_binary(id) do
    cond do
      MostrCompat.legacy_reference?(id) -> {:error, :native_nostr_required}
      BridgyCompat.legacy_reference?(id) -> {:error, :native_atproto_required}
      true -> fetch_activitypub_collection(id)
    end
  end

  def fetch_remote_collection_document(_id),
    do: {:error, "id must be a string"}

  defp fetch_native_bridge_object(id) do
    case BridgyCompat.fetch_native_object(id) do
      result when result in [:miss, :not_applicable] -> MostrCompat.fetch_native_object(id)
      result -> result
    end
  end

  defp fetch_activitypub_collection(id) do
    if Pleroma.Federation.enabled?() do
      do_fetch_activitypub_collection(id)
    else
      {:error, :federation_disabled}
    end
  end

  defp do_fetch_activitypub_collection(id) do
    Logger.debug("Fetching collection #{UriHelper.log_safe_url(id)} via AP")

    with {:scheme, true} <- {:scheme, String.starts_with?(id, "http")},
         {:dormant, false} <- {:dormant, Instances.dormant?(id)},
         {:ok, body, final_url} <- get_object(id),
         {:ok, data} <- safe_json_decode(body),
         :ok <- contain_final_response_origin(id, final_url, data),
         :ok <- contain_collection_origin(id, data) do
      if not Instances.reachable?(id) do
        Instances.set_reachable(id)
      end

      {:ok, data}
    else
      {:scheme, _} ->
        {:error, "Unsupported URI scheme"}

      {:dormant, true} ->
        {:error, :unreachable_host}

      {:error, e} ->
        maybe_record_transient_fetch_failure(id, e)
        {:error, e}

      e ->
        {:error, e}
    end
  end

  defp maybe_record_transient_fetch_failure(id, error)
       when error in @transient_transport_errors do
    Instances.record_failure(id, error, source: "object_fetch")
  end

  defp maybe_record_transient_fetch_failure(_id, _error), do: :ok

  defp contain_fetched_identifier(id, _final_url, %{"id" => id}), do: :ok

  # A redirect to the object's own canonical identifier is authoritative
  # evidence for a human permalink alias. A same-origin document that merely
  # claims a different id is not: without a redirect or advertised `url`, that
  # behavior could turn any JSON endpoint into an object-identity alias.
  defp contain_fetched_identifier(id, final_url, %{"id" => canonical_id} = data)
       when is_binary(final_url) and is_binary(canonical_id) do
    advertised_alias? = advertised_identifier?(data["url"], id)

    canonical_redirect? =
      same_origin?(id, canonical_id) and same_resource_url?(final_url, canonical_id)

    canonical_path_alias? = trailing_slash_identifier_alias?(id, canonical_id)

    if advertised_alias? or canonical_redirect? or canonical_path_alias?,
      do: :ok,
      else: {:error, :object_identifier_mismatch}
  end

  defp contain_fetched_identifier(id, _final_url, %{"url" => url}) do
    if advertised_identifier?(url, id),
      do: :ok,
      else: {:error, :object_identifier_mismatch}
  end

  defp contain_fetched_identifier(_id, _final_url, _data),
    do: {:error, :object_identifier_mismatch}

  defp advertised_identifier?(identifier, expected) when is_binary(identifier),
    do: identifier == expected

  defp advertised_identifier?(identifiers, expected) when is_list(identifiers),
    do: Enum.any?(identifiers, &advertised_identifier?(&1, expected))

  defp advertised_identifier?(%{"href" => identifier}, expected),
    do: advertised_identifier?(identifier, expected)

  defp advertised_identifier?(%{"id" => identifier}, expected),
    do: advertised_identifier?(identifier, expected)

  defp advertised_identifier?(_identifier, _expected), do: false

  defp contain_object_origin(id, data) do
    case Containment.contain_origin_from_id(id, data) do
      :ok -> :ok
      _ -> {:error, :object_origin_mismatch}
    end
  end

  # A migrated permalink can redirect across origins while retaining its old
  # URL in the canonical document. This is a resolution hint, not permission
  # to ingest that response under the old identity. The high-level fetcher
  # independently resolves the canonical ID through normal MRF, HTTP, actor,
  # and object containment checks, with at most one such transition.
  defp contain_response_object_origin(id, final_url, %{"id" => canonical_id} = data)
       when is_binary(canonical_id) do
    case contain_object_origin(id, data) do
      :ok ->
        :ok

      error ->
        if not same_origin?(id, final_url) and same_origin?(final_url, canonical_id) and
             advertised_identifier?(data["url"], id) do
          {:error, {:canonical_object_redirect, canonical_id}}
        else
          error
        end
    end
  end

  defp contain_response_object_origin(id, _final_url, data), do: contain_object_origin(id, data)

  defp contain_collection_origin(id, %{"id" => _} = data) do
    case Containment.contain_origin_from_id(id, data) do
      :ok -> :ok
      _ -> {:error, :collection_origin_mismatch}
    end
  end

  defp contain_collection_origin(id, %{"partOf" => part_of, "type" => type})
       when is_binary(part_of) and type in @collection_types do
    if same_origin?(id, part_of),
      do: :ok,
      else: {:error, :collection_origin_mismatch}
  end

  defp contain_collection_origin(_id, %{"type" => type} = data) when type in @collection_types do
    if collection_shape?(data),
      do: :ok,
      else: {:error, :collection_origin_mismatch}
  end

  defp contain_collection_origin(_id, _data), do: {:error, :collection_origin_mismatch}

  defp collection_shape?(data) do
    Enum.any?(~w(first items orderedItems totalItems partOf), &Map.has_key?(data, &1))
  end

  defp same_origin?(left, right) do
    left_uri = URI.parse(left)
    right_uri = URI.parse(right)

    valid_http_origin?(left_uri) and
      valid_http_origin?(right_uri) and
      left_uri.scheme == right_uri.scheme and
      normalize_host(left_uri.host) == normalize_host(right_uri.host) and
      effective_port(left_uri) == effective_port(right_uri)
  end

  # A number of long-form publishers canonicalize an apex host to its www
  # alias while preserving the same scheme and port. This is the only host
  # alias accepted here; arbitrary sibling-domain redirects remain rejected.
  defp same_www_alias_origin?(left, right) do
    left_uri = URI.parse(left)
    right_uri = URI.parse(right)

    valid_http_origin?(left_uri) and
      valid_http_origin?(right_uri) and
      left_uri.scheme == right_uri.scheme and
      effective_port(left_uri) == effective_port(right_uri) and
      www_alias_hosts?(normalize_host(left_uri.host), normalize_host(right_uri.host))
  end

  defp www_alias_hosts?(left, right) do
    case {String.starts_with?(left, "www."), String.starts_with?(right, "www.")} do
      {true, false} -> String.trim_leading(left, "www.") == right
      {false, true} -> left == String.trim_leading(right, "www.")
      _ -> false
    end
  end

  defp valid_http_origin?(%URI{scheme: scheme, host: host}) do
    scheme in ["http", "https"] and is_binary(host) and host != ""
  end

  # Legacy actors can retain an HTTP identifier while their server upgrades
  # the exact resource to HTTPS. This exception changes transport only; the
  # fetched document must still pass its original identifier/origin checks.
  defp same_https_upgrade_resource?(request_url, final_url) do
    with %URI{scheme: "http", host: host, port: 80, userinfo: nil} = requested
         when is_binary(host) and host != "" <- URI.parse(request_url),
         %URI{scheme: "https", host: secure_host, port: 443, userinfo: nil}
         when is_binary(secure_host) and secure_host != "" <- URI.parse(final_url),
         true <- normalize_host(host) == normalize_host(secure_host) do
      requested
      |> Map.put(:scheme, "https")
      |> Map.put(:port, 443)
      |> Map.put(:host, secure_host)
      |> URI.to_string()
      |> same_resource_url?(final_url)
    else
      _ -> false
    end
  end

  defp contain_final_response_origin(request_url, final_url, data)
       when is_binary(request_url) and is_binary(final_url) and is_map(data) do
    if allowed_final_resource_transition?(request_url, final_url) do
      :ok
    else
      contain_authoritative_response_origin(final_url, data)
    end
  end

  defp contain_final_response_origin(_request_url, _final_url, _data),
    do: {:error, :final_response_origin_mismatch}

  defp allowed_final_resource_transition?(request_url, final_url) do
    same_resource_url?(request_url, final_url) or
      same_www_alias_origin?(request_url, final_url) or
      same_https_upgrade_resource?(request_url, final_url)
  end

  defp contain_authoritative_response_origin(final_url, data) do
    case authoritative_response_identifier(data) do
      identifier when is_binary(identifier) ->
        if same_origin?(final_url, identifier) or same_www_alias_origin?(final_url, identifier),
          do: :ok,
          else: {:error, :final_response_origin_mismatch}

      _ ->
        {:error, :final_response_origin_mismatch}
    end
  end

  defp authoritative_response_identifier(%{"id" => id}) when is_binary(id), do: id

  defp authoritative_response_identifier(%{"partOf" => part_of}) when is_binary(part_of),
    do: part_of

  defp authoritative_response_identifier(%{"url" => url}) when is_binary(url), do: url

  defp authoritative_response_identifier(%{"url" => %{"href" => url}}) when is_binary(url),
    do: url

  defp authoritative_response_identifier(%{"url" => %{"id" => url}}) when is_binary(url), do: url
  defp authoritative_response_identifier(_data), do: nil

  defp same_resource_url?(left, right) do
    normalize_resource_url(left) == normalize_resource_url(right)
  end

  # BookWyrm and a few other ActivityPub implementations use both the
  # slashless and trailing-slash forms of an actor URL. Treat only that exact
  # path spelling difference as an alias; query and fragment changes remain
  # distinct identifiers and origin containment remains mandatory.
  defp trailing_slash_identifier_alias?(left, right)
       when is_binary(left) and is_binary(right) do
    left_uri = URI.parse(left)
    right_uri = URI.parse(right)

    same_origin?(left, right) and
      left_uri.query == right_uri.query and
      left_uri.fragment == right_uri.fragment and
      trailing_slash_path_alias?(left_uri.path, right_uri.path)
  end

  defp trailing_slash_identifier_alias?(_left, _right), do: false

  defp trailing_slash_path_alias?(left, right) when is_binary(left) and is_binary(right) do
    left <> "/" == right or right <> "/" == left
  end

  defp trailing_slash_path_alias?(_left, _right), do: false

  defp normalize_resource_url(url) when is_binary(url) do
    url
    |> URI.parse()
    |> Map.put(:fragment, nil)
    |> URI.to_string()
  end

  # Normalize DNS names before origin comparison. The caller still compares
  # scheme and effective port; IP literals and invalid IDNA labels retain the
  # prior case-insensitive literal comparison.
  defp normalize_host(host) when is_binary(host) do
    case :idna.encode(String.to_charlist(host)) do
      encoded when is_list(encoded) ->
        encoded |> List.to_string() |> String.downcase()

      _ ->
        String.downcase(host)
    end
  rescue
    _ -> String.downcase(host)
  catch
    _kind, _reason -> String.downcase(host)
  end

  defp normalize_host(_host), do: nil

  defp effective_port(%URI{port: nil, scheme: scheme}), do: URI.default_port(scheme)
  defp effective_port(%URI{port: port}), do: port

  defp resolve_html_canonical_object(id, options, original_error) do
    case fetch_html_canonical_url(id) do
      {:ok, canonical_id} ->
        fetch_object_from_id(canonical_id, options)

      _ ->
        log_fetch_error(id, {:error, original_error})
        {:error, original_error}
    end
  end

  defp fetch_html_canonical_url(id) do
    headers = [{"accept", "text/html, application/xhtml+xml;q=0.9"}]

    with {:ok, %{status: status, body: body, headers: response_headers} = response}
         when status in 200..299 and is_binary(body) <-
           HTTP.get(
             id,
             headers,
             signed_fetch_options()
             |> Keyword.put(:federation_policy, true)
             |> Keyword.put(:adapter, max_body: @max_canonical_html_bytes)
           ),
         true <- html_response?(response_headers),
         true <- byte_size(body) <= @max_canonical_html_bytes,
         final_url <- response_url(response, id),
         true <- same_origin?(id, final_url),
         canonical when is_binary(canonical) <- html_canonical_url(final_url, body),
         true <- safe_html_canonical_url?(canonical, id, final_url) do
      {:ok, canonical}
    else
      _ -> {:error, :canonical_not_found}
    end
  end

  defp html_response?(headers) when is_list(headers) do
    case List.keyfind(headers, "content-type", 0) do
      {_, content_type} ->
        not is_nil(
          Pleroma.Web.MediaType.match(content_type, [
            {"text", "html"},
            {"application", "xhtml+xml"}
          ])
        )

      _ ->
        false
    end
  end

  defp html_response?(_headers), do: false

  defp html_canonical_url(base_url, body) do
    ~r/<link\b[^>]*>/i
    |> Regex.scan(body)
    |> Enum.find_value(fn [tag] ->
      rel = html_attribute(tag, "rel") || ""
      href = html_attribute(tag, "href")

      if is_binary(href) and canonical_relation?(rel) do
        base_url
        |> URI.merge(href)
        |> to_string()
      end
    end)
  rescue
    _ -> nil
  end

  defp canonical_relation?(rel) do
    rel
    |> String.downcase()
    |> String.split(~r/\s+/, trim: true)
    |> Enum.member?("canonical")
  end

  defp html_attribute(tag, attribute) do
    case Regex.run(~r/\b#{Regex.escape(attribute)}\s*=\s*(['"])(.*?)\1/i, tag) do
      [_all, _quote, value] -> HtmlEntities.decode(value)
      _ -> nil
    end
  end

  defp safe_html_canonical_url?(canonical, request_url, final_url) do
    with true <- byte_size(canonical) <= @max_canonical_url_bytes,
         %URI{scheme: request_scheme} <- URI.parse(request_url),
         %URI{scheme: scheme, host: host, userinfo: nil, fragment: nil}
         when scheme in ["http", "https"] and is_binary(host) and host != "" <-
           URI.parse(canonical),
         false <- request_scheme == "https" and scheme != "https",
         false <- same_resource_url?(canonical, request_url),
         false <- same_resource_url?(canonical, final_url),
         true <- MRF.id_filter(canonical) do
      true
    else
      _ -> false
    end
  rescue
    _ -> false
  end

  defp get_object(id, actor? \\ false) do
    # Prefetches and collection reads bypass the object-ingestion cache, whose
    # key also varies with thread depth. A peer's rate limit must survive those
    # caller differences. Keep only 429 failures here: successful responses and
    # permission failures still require a fresh signed request and containment.
    cache_key =
      {:remote_object_rate_limit, id, Config.get([:activitypub, :sign_object_fetches], false)}

    case cached_object_rate_limit(cache_key) do
      {:error, {:http, 429}} ->
        {:error, :cached_remote_rate_limit}

      _ ->
        result = request_object(id, actor?)
        remember_object_rate_limit(cache_key, result)
        result
    end
  end

  defp cached_object_rate_limit(cache_key) do
    case @cachex.get(:object_cache, cache_key) do
      {:ok, {:error, {:http, 429}} = result} -> result
      _ -> nil
    end
  rescue
    _ -> nil
  catch
    _, _ -> nil
  end

  defp remember_object_rate_limit(cache_key, {:error, {:http, 429}} = result) do
    # This is a short local burst guard, not a replacement for worker backoff.
    # Do not wrap the network request in cache-error recovery: a cache outage
    # must neither lose its result nor issue the same HTTP request twice.
    @cachex.put(:object_cache, cache_key, result, expire: @remote_fetch_failure_ttl)
  rescue
    _ -> :ok
  catch
    _, _ -> :ok
  end

  defp remember_object_rate_limit(_cache_key, _result), do: :ok

  defp normalize_remote_rate_limit({:error, :cached_remote_rate_limit}),
    do: {:error, {:http, 429}}

  defp normalize_remote_rate_limit(result), do: result

  defp signature_authentication_failure?(response),
    do: Pleroma.HTTP.SignatureAuthenticationFailure.retryable?(response)

  defp request_object(id, actor?) do
    actor =
      if Config.get([:activitypub, :sign_object_fetches]),
        do: InternalFetchActor.get_actor(),
        else: nil

    # One owner encloses redirects, alternates, Accept negotiation and the
    # narrowly permitted relay-signer retry. Discovery is not identity proof;
    # decoded results still pass the existing containment and MRF pipeline.
    # ActivityPub requires the profiled JSON-LD type for retrieval. Some peers
    # only handle a single Accept value, while legacy peers need the broad list
    # or the single ActivityPub type. Reuse the same budget for each form.
    options = [
      timeout: document_timeout_ms(),
      fallback_accepts: [
        Pleroma.Constants.activity_json_accept_header(),
        "application/activity+json"
      ]
    ]

    ActivityPubDocument.load(
      id,
      Pleroma.Constants.activity_json_canonical_mime_type(),
      fn url, negotiated_accept, budget ->
        request_document(url, negotiated_accept, actor, true, budget, actor?)
      end,
      options
    )
  end

  defp document_timeout_ms do
    case Config.get([:http, :document_timeout], 30_000) do
      timeout when is_integer(timeout) and timeout in 1..30_000 -> timeout
      _ -> 30_000
    end
  end

  defp request_document(id, accept, actor, relay_retry?, budget, actor?) do
    date = Pleroma.Signature.signed_date()

    headers =
      [
        {"accept", accept}
      ]
      |> maybe_date_fetch(date)
      |> sign_fetch(id, date, actor)

    options =
      signed_fetch_options(actor, budget)
      |> Keyword.put(:federation_policy, true)
      |> Keyword.put(:classify_cached_dns, actor?)

    case HTTP.get(id, headers, options) do
      {:ok, %{status: code} = response} when code in 200..299 or code == 406 ->
        {:ok, response}

      {:ok, %{status: 401} = response} when relay_retry? and not is_nil(actor) ->
        maybe_retry_document_as_relay(response, id, accept, budget, actor?)

      {:ok, %{status: code}} when code in [401, 403] ->
        {:error, :forbidden}

      {:ok, %{status: code}} when code in [404, 410] ->
        {:error, :not_found}

      {:ok, %{status: 429} = response} ->
        if Pleroma.Tesla.Middleware.RemoteCooldown.cached_response?(response),
          do: {:error, :cached_remote_rate_limit},
          else: {:error, {:http, 429}}

      {:ok, %{status: code}} ->
        {:error, {:http, code}}

      {:error, e} ->
        {:error, e}

      e ->
        {:error, e}
    end
  end

  # Some peers reject the internal service actor but accept the relay. A retry
  # requires a stated signature failure and retains the original document budget.
  defp maybe_retry_document_as_relay(response, id, accept, budget, actor?) do
    if signature_authentication_failure?(response) do
      retry_document_as_relay(Relay.get_actor(), id, accept, budget, actor?)
    else
      {:error, :forbidden}
    end
  end

  defp retry_document_as_relay(%User{} = relay, id, accept, budget, actor?) do
    request_document(DocumentBudget.current_url(budget, id), accept, relay, false, budget, actor?)
  end

  defp retry_document_as_relay(_relay, _id, _accept, _budget, _actor?), do: {:error, :forbidden}

  defp response_url(%{url: url}, _request_url) when is_binary(url) and url != "", do: url
  defp response_url(_response, request_url), do: request_url

  defp safe_json_decode(nil), do: {:ok, nil}

  defp safe_json_decode(json) do
    with {:ok, data} <- Jason.decode(json),
         true <- Pleroma.Web.ActivityPub.JSONSafety.storable?(data) do
      {:ok, data}
    else
      false -> {:error, :invalid_json_value}
      error -> error
    end
  end
end

# End of fetcher.ex.
