# Unfathomably BE
# ----------------
#
# File: nostr/private_messages.ex
#
# Purpose:
#   Project native Nostr private messages into the existing ActivityPub chat
#   model without exposing plaintext or private keys to browser clients.
#
# Responsibilities:
#   - validate NIP-17, NIP-44, and NIP-59 message envelopes
#   - publish server-side gift wraps for local ActivityPub actors
#   - decrypt gift wraps addressed to local actors
#   - retain NIP-17 private-message relay preferences
#   - map accepted messages into normal ChatMessage activities
#
# This file intentionally does NOT expose private keys, bridge attachments
# without encryption, or turn private messages into public status objects.

defmodule Pleroma.Nostr.PrivateMessages do
  require Logger

  alias Nostr.Event, as: NostrEvent
  alias Nostr.NIP17
  alias Nostr.NIP44
  alias Nostr.Tag, as: NostrTag
  alias Pleroma.Activity
  alias Pleroma.Config
  alias Pleroma.Nostr, as: NostrBridge
  alias Pleroma.Nostr.Entity
  alias Pleroma.Nostr.Identity
  alias Pleroma.Nostr.Keys
  alias Pleroma.Nostr.Protocol
  alias Pleroma.Nostr.Store
  alias Pleroma.Object
  alias Pleroma.User
  alias Pleroma.Web.CommonAPI

  @gift_wrap_kind 1_059
  @seal_kind 13
  @message_kind 14
  @relay_list_kind 10_050
  @max_ciphertext_bytes 131_072
  @max_message_bytes 16_384
  @max_subject_bytes 256
  @max_relay_count 16
  @max_relay_metadata_tags 4
  @max_tag_count 64
  @max_tag_value_bytes 2_048
  @default_history_seconds 30 * 24 * 60 * 60

  def validate(%{"kind" => @gift_wrap_kind, "tags" => tags} = event) when is_list(tags) do
    with {:ok, _validated_event} <- Protocol.validate_event(event),
         [recipient] <- Protocol.tag_values(event, "p"),
         true <- is_binary(recipient) and byte_size(recipient) == 64 and valid_pubkey?(recipient),
         true <- length(tags) <= @max_tag_count and Enum.all?(tags, &valid_gift_wrap_tag?/1),
         true <- bounded_binary?(event["content"], 1, @max_ciphertext_bytes) do
      :ok
    else
      _ -> invalid("NIP-59 gift wraps require one valid recipient and bounded ciphertext")
    end
  end

  # NIP-59 live wraps use the same signed outer envelope, but can carry
  # routing/PoW metadata. They are ephemeral transport, not offline NIP-17
  # chat entries, and must never reach the persistent chat projection.
  def validate(%{"kind" => 21_059} = event) do
    with {:ok, _verified} <- Protocol.validate_event(event),
         [recipient] <- Protocol.tag_values(event, "p"),
         true <- is_binary(recipient) and byte_size(recipient) == 64 and valid_pubkey?(recipient),
         true <- bounded_binary?(event["content"], 1, @max_ciphertext_bytes) do
      :ok
    else
      _invalid -> invalid("NIP-59 live wraps require one valid recipient and bounded ciphertext")
    end
  end

  def validate(%{"kind" => @relay_list_kind, "content" => content, "tags" => tags})
      when is_list(tags) do
    # NIP-31 and NIP-89 metadata is commonly attached to otherwise standard
    # events. It describes the event or client and must never become a relay
    # destination, so relay and metadata limits are counted independently.
    relay_count = Enum.count(tags, &match?(["relay", _relay_url], &1))
    metadata_count = length(tags) - relay_count

    if content == "" and relay_count <= @max_relay_count and
         metadata_count <= @max_relay_metadata_tags and
         Enum.all?(tags, &valid_relay_list_tag?/1) do
      :ok
    else
      invalid("NIP-17 relay lists may contain only bounded relay and metadata tags")
    end
  end

  def validate(_event), do: invalid("unsupported private-message event")

  def validate_outbound(%User{} = sender, %User{} = recipient, content, opts) do
    case Identity.get_by_user(recipient) do
      %Entity{kind: "mirror_profile"} = entity ->
        if sender.local == true and opts[:nostr_ingest] != true do
          cond do
            opts[:media_id] ->
              {:error, "Encrypted attachments are not yet supported for native Nostr chats"}

            not bounded_binary?(content, 1, @max_message_bytes) ->
              {:error, "Native Nostr chats require a non-empty text message"}

            recipient_relays(recipient, entity) == [] ->
              {:error, "This Nostr account has not advertised an available private-message inbox"}

            true ->
              :ok
          end
        else
          :ok
        end

      _other ->
        :ok
    end
  end

  def validate_outbound(_sender, _recipient, _content, _opts), do: :ok

  def publish_chat_message(
        %Activity{} = activity,
        %User{} = sender,
        %User{} = recipient,
        content,
        publisher
      )
      when is_function(publisher, 3) do
    with true <- NostrBridge.bridge_enabled?(),
         %User{local: true, is_active: true} = sender <- User.get_by_id(sender.id),
         false <- Identity.mirror?(sender),
         %Entity{kind: "mirror_profile", pubkey: recipient_pubkey} = entity <-
           Identity.get_by_user(recipient),
         [_relay | _rest] = inbox_relays <- recipient_relays(recipient, entity),
         true <- bounded_binary?(content, 1, @max_message_bytes),
         {:ok, private_key} <- Keys.private_key("actor:#{sender.id}"),
         {:ok, gift_wraps} <- NIP17.send_dm(private_key, [recipient_pubkey], content),
         :ok <-
           publish_gift_wraps(
             gift_wraps,
             recipient_pubkey,
             inbox_relays,
             sender_relays(),
             activity_mapping(activity),
             publisher
           ) do
      :ok
    else
      false -> :ok
      nil -> :ok
      [] -> {:error, :private_message_inbox_unavailable}
      {:error, _reason} = error -> error
      _other -> :ok
    end
  end

  def publish_chat_message(_activity, _sender, _recipient, _content, _publisher), do: :ok

  def publish_relay_list(
        %User{local: true, id: actor_id},
        %Entity{},
        private_key,
        relays,
        publisher
      )
      when is_binary(actor_id) and is_binary(private_key) and is_list(relays) and
             is_function(publisher, 3) do
    # Profile jobs can outlive their cached sender. This is a new advertisement,
    # not removal work, even if the caller already holds a derived signing key.
    with %User{local: true, is_active: true} <- User.get_by_id(actor_id) do
      advertised_relays = sender_relays(relays)
      tags = Enum.map(advertised_relays, &["relay", &1])

      with {:ok, event} <- Protocol.sign_event(@relay_list_kind, tags, "", private_key),
           :ok <- publisher.(event, advertised_relays, []) do
        :ok
      end
    else
      _inactive_or_missing -> :ok
    end
  end

  def publish_relay_list(_actor, _entity, _private_key, _relays, _publisher), do: :ok

  def import_relay_list(%{"pubkey" => pubkey} = event, _relay_url) do
    with :ok <- validate(event),
         relays <- relay_tags(event),
         {:ok, _user} <-
           Identity.update_nostr_extension(pubkey, fn extension ->
             Map.put(extension, "dm_relays", relays)
           end) do
      :ok
    else
      # The envelope validator returns a three-element client error. A
      # two-element identity/persistence failure is operational and must reach
      # the ingest worker rather than acknowledging an inbox update we lost.
      {:error, _reason} -> {:error, :private_message_inbox_update_failed}
      _invalid -> :ok
    end
  end

  def import_relay_list(_event, _relay_url), do: :ok

  # Outer keys are deliberately random. Admission is bound to a real local
  # recipient; only the decrypted, signed seal can identify the sender.
  def receivable?(%{"kind" => kind} = event) when kind in [1_059, 21_059],
    do: match?({:ok, _recipient}, authorized_recipient(event))

  def receivable?(_event), do: false

  def import(%{"kind" => @gift_wrap_kind, "id" => event_id} = event, stored, relay_url) do
    with :ok <- validate_import_envelope(event),
         {:ok, recipient} <- authorized_recipient(event),
         {:ok, private_key} <- recipient_key(recipient, event),
         {:ok, message} <- decode_import_message(event, private_key),
         {:ok, sender} <- resolve_message_sender(message, relay_url),
         :ok <- check_chat_policy(sender, recipient, message),
         {:ok, activity} <- project_message(sender, recipient, message, event),
         :ok <- map_projected_message(stored, activity) do
      :ok
    else
      {:ignore, reason} ->
        Logger.debug("Discarding invalid or unauthorized Nostr private message",
          relay: relay_url,
          event_id: event_id,
          reason: reason
        )

        :ok

      {:error, _stage} = error ->
        error
    end
  end

  def import(_event, _stored, _relay_url), do: :ok

  def decode_message(event, private_key, expected_recipient)
      when is_map(event) and is_binary(private_key) and is_binary(expected_recipient) do
    with :ok <- validate(event),
         {:ok, seal_json} <- safe_decrypt(event["content"], private_key, event["pubkey"]),
         {:ok, seal} <- decode_json_object(seal_json),
         :ok <- validate_seal(seal),
         {:ok, rumor_json} <- safe_decrypt(seal["content"], private_key, seal["pubkey"]),
         {:ok, rumor} <- decode_json_object(rumor_json),
         :ok <- validate_rumor(rumor, seal["pubkey"], expected_recipient) do
      {:ok,
       %{
         content: rumor["content"],
         created_at: DateTime.from_unix!(rumor["created_at"]),
         receivers: tag_values(rumor, "p"),
         reply_to: tag_values(rumor, "e") |> List.first(),
         sender_pubkey: rumor["pubkey"],
         rumor_id: rumor["id"],
         subject: tag_values(rumor, "subject") |> List.first()
       }}
    end
  rescue
    _error -> {:error, :invalid_private_message}
  catch
    :exit, _reason -> {:error, :invalid_private_message}
  end

  def decode_message(_event, _private_key, _expected_recipient),
    do: {:error, :invalid_private_message}

  def subscription_since do
    seconds =
      case Config.get([NostrBridge, :private_message_history_seconds], @default_history_seconds) do
        value when is_integer(value) and value >= 300 and value <= 90 * 24 * 60 * 60 -> value
        _other -> @default_history_seconds
      end

    System.system_time(:second) - seconds
  end

  defp publish_gift_wraps(
         gift_wraps,
         recipient_pubkey,
         recipient_relays,
         sender_relays,
         mapping,
         publisher
       ) do
    Enum.reduce_while(gift_wraps, :ok, fn gift_wrap, :ok ->
      relays =
        if gift_wrap.recipient == recipient_pubkey, do: recipient_relays, else: sender_relays

      case publisher.(wire_event(gift_wrap.event), relays, mapping) do
        :ok -> {:cont, :ok}
        {:error, _reason} = error -> {:halt, error}
        other -> {:halt, {:error, other}}
      end
    end)
  end

  defp wire_event(%NostrEvent{} = event) do
    %{
      "id" => event.id,
      "pubkey" => event.pubkey,
      "kind" => event.kind,
      "tags" => Enum.map(event.tags, &wire_tag/1),
      "created_at" => DateTime.to_unix(event.created_at),
      "content" => event.content,
      "sig" => event.sig
    }
  end

  defp wire_tag(%NostrTag{type: type, data: nil}), do: [Atom.to_string(type)]

  defp wire_tag(%NostrTag{type: type, data: data, info: info}),
    do: [Atom.to_string(type), data | info]

  defp activity_mapping(activity) do
    object = Object.normalize(activity, fetch: false)

    [
      ap_activity_id: activity.id,
      ap_object_id: object && object.data["id"]
    ]
  end

  defp validate_import_envelope(event) do
    case validate(event) do
      :ok -> :ok
      _invalid -> {:ignore, :invalid_envelope}
    end
  end

  defp authorized_recipient(event) do
    case local_recipient(event) do
      %Entity{kind: "local_actor", user: %User{local: true, is_active: true} = recipient}
      when recipient.accepts_chat_messages != false ->
        {:ok, recipient}

      _unavailable ->
        {:ignore, :recipient_unavailable}
    end
  end

  defp recipient_key(recipient, event) do
    case Keys.private_key("actor:#{recipient.id}") do
      {:ok, private_key} ->
        if Nostr.Crypto.pubkey(private_key) == recipient_pubkey(event),
          do: {:ok, private_key},
          else: {:error, :private_message_key_mismatch}

      _unavailable ->
        {:error, :private_message_key_unavailable}
    end
  end

  defp decode_import_message(event, private_key) do
    case decode_message(event, private_key, recipient_pubkey(event)) do
      {:ok, message} -> {:ok, message}
      {:error, reason} -> {:ignore, reason}
    end
  end

  defp resolve_message_sender(message, relay_url) do
    case Identity.resolve(%{type: :profile, pubkey: message.sender_pubkey, relays: [relay_url]}) do
      {:ok, %User{} = sender} -> {:ok, sender}
      _failure -> {:error, :private_message_sender_resolution_failed}
    end
  end

  defp check_chat_policy(sender, recipient, message) do
    limit = Config.get([:instance, :chat_limit], 5_000)

    cond do
      sender.is_active != true ->
        {:ignore, :inactive_sender}

      User.blocks?(recipient, sender) or User.blocks?(sender, recipient) ->
        {:ignore, :blocked_participant}

      is_integer(limit) and limit >= 0 and String.length(message.content) > limit ->
        {:ignore, :chat_length_policy}

      true ->
        :ok
    end
  end

  defp project_message(sender, recipient, message, event) do
    # The verified rumor is stable across rewrapping. Scope its hash to both
    # parties; the core object lock and idempotent Create lookup then work
    # across database connections and application nodes, not just a cache.
    message_id =
      [recipient_pubkey(event), message.sender_pubkey, message.rumor_id]
      |> Jason.encode!()
      |> then(&:crypto.hash(:sha256, &1))
      |> Base.encode16(case: :lower)

    case CommonAPI.post_chat_message(sender, recipient, message.content,
           local: false,
           nostr_ingest: true,
           nostr_event_id: event["id"],
           nostr_message_id: message_id,
           published: message.created_at
         ) do
      {:ok, %Activity{} = activity} -> {:ok, activity}
      {:reject, _moderation} -> {:ignore, :moderation_rejected}
      _failure -> recover_projected_message(sender, recipient, message_id)
    end
  end

  # Chat validation may reject an existing object before Pipeline reaches its
  # idempotent Create guard. Recover only the committed winner for this verified
  # rumor and both participants. A similarly named object, changed recipient or
  # unrelated storage failure must remain an operational error.
  defp recover_projected_message(sender, recipient, message_id) do
    object_id = "#{Pleroma.Web.Endpoint.url()}/objects/nostr-dm-#{message_id}"

    with %Activity{actor: actor, data: %{"type" => "Create", "object" => ^object_id}} = activity <-
           Activity.get_create_by_object_ap_id(object_id),
         true <- actor == sender.ap_id,
         true <- activity.data["to"] == [recipient.ap_id],
         %Object{data: %{"type" => "ChatMessage", "to" => [recipient_id]}} <-
           Object.get_by_ap_id(object_id),
         true <- recipient_id == recipient.ap_id do
      {:ok, activity}
    else
      _missing_or_mismatched -> {:error, :private_message_chat_projection_failed}
    end
  end

  defp map_projected_message(stored, activity) do
    object = Object.normalize(activity, fetch: false)

    case claim_projection(stored, activity, object && object.data["id"]) do
      :ok -> :ok
      _failure -> {:error, :private_message_mapping_failed}
    end
  end

  # The hint is metadata only; it cannot select a relay, recipient or signer.
  defp valid_gift_wrap_tag?(["p", _recipient]), do: true

  defp valid_gift_wrap_tag?(["p", _recipient, relay_hint]) when is_binary(relay_hint),
    do:
      bounded_binary?(relay_hint, 1, @max_tag_value_bytes) and
        is_binary(Protocol.normalize_relay_url(relay_hint))

  defp valid_gift_wrap_tag?(["expiration", timestamp]) when is_binary(timestamp) do
    case Integer.parse(timestamp) do
      {value, ""} when value in 0..9_999_999_999 -> true
      _invalid -> false
    end
  end

  defp valid_gift_wrap_tag?(["alt", description]),
    do: bounded_binary?(description, 1, @max_tag_value_bytes)

  defp valid_gift_wrap_tag?(_tag), do: false

  defp claim_projection(%{id: event_id}, activity, object_id) do
    case Store.claim_activity(event_id, activity.id, object_id) do
      {:ok, _claim} -> :ok
      {:error, _reason} = error -> error
    end
  end

  defp claim_projection(_stored, _activity, _object_id), do: :ok

  defp local_recipient(event) do
    event
    |> recipient_pubkey()
    |> Identity.get_profile()
  end

  defp recipient_pubkey(event), do: Protocol.tag_value(event, "p")

  # NIP-17 kind10050 is explicit inbox consent. Public profile relays and
  # discovery defaults do not imply private-message readiness. An empty or
  # disallowed advertised list withdraws consent; never reconstruct it from
  # the actor's ordinary public relay metadata.
  defp recipient_relays(recipient, _entity) do
    case recipient.actor_extensions do
      %{"nostr" => %{"dm_relays" => relays}} when is_list(relays) -> allowed_relays(relays)
      %{nostr: %{dm_relays: relays}} when is_list(relays) -> allowed_relays(relays)
      _unadvertised -> []
    end
  end

  defp sender_relays(extra_relays \\ []) do
    allowed_relays([
      NostrBridge.relay_url()
      | extra_relays ++ NostrBridge.profile_discovery_relays()
    ])
  end

  defp allowed_relays(relays) do
    relays
    |> Enum.map(&Protocol.normalize_relay_url/1)
    |> Enum.filter(&is_binary/1)
    |> Enum.filter(&NostrBridge.allowed_relay?/1)
    |> Enum.uniq()
    |> Enum.take(@max_relay_count)
  end

  defp relay_tags(event) do
    event
    |> Protocol.tag_values("relay")
    |> allowed_relays()
  end

  defp safe_decrypt(payload, private_key, pubkey) do
    case NIP44.decrypt(payload, private_key, pubkey) do
      {:ok, plaintext} when is_binary(plaintext) -> {:ok, plaintext}
      _other -> {:error, :decrypt_failed}
    end
  rescue
    _error -> {:error, :decrypt_failed}
  catch
    :exit, _reason -> {:error, :decrypt_failed}
  end

  defp decode_json_object(value) when is_binary(value) do
    case Jason.decode(value) do
      {:ok, %{} = object} -> {:ok, object}
      _other -> {:error, :invalid_encrypted_json}
    end
  end

  defp validate_seal(%{"kind" => @seal_kind, "tags" => []} = seal) do
    case Protocol.validate_event(seal) do
      {:ok, _validated_seal} -> :ok
      _other -> {:error, :invalid_seal}
    end
  end

  defp validate_seal(_seal), do: {:error, :invalid_seal}

  defp validate_rumor(
         %{
           "id" => id,
           "pubkey" => pubkey,
           "kind" => @message_kind,
           "tags" => tags,
           "created_at" => created_at,
           "content" => content
         } = rumor,
         seal_pubkey,
         expected_recipient
       )
       when is_list(tags) and is_integer(created_at) do
    receivers = tag_values(rumor, "p")
    now = System.system_time(:second)

    cond do
      pubkey != seal_pubkey -> {:error, :sender_mismatch}
      not valid_pubkey?(pubkey) -> {:error, :invalid_sender}
      id != Protocol.compute_id(rumor) -> {:error, :invalid_rumor_id}
      created_at > now + 600 -> {:error, :future_message}
      not bounded_binary?(content, 1, @max_message_bytes) -> {:error, :invalid_content}
      length(tags) > @max_tag_count -> {:error, :too_many_tags}
      not Enum.all?(tags, &valid_message_tag?/1) -> {:error, :invalid_message_tag}
      expected_recipient not in receivers -> {:error, :recipient_mismatch}
      true -> :ok
    end
  end

  defp validate_rumor(_rumor, _seal_pubkey, _expected_recipient),
    do: {:error, :invalid_rumor}

  defp tag_values(%{"tags" => tags}, name) when is_list(tags) do
    Enum.flat_map(tags, fn
      [^name, value | _rest] when is_binary(value) -> [value]
      _other -> []
    end)
  end

  defp tag_values(_event, _name), do: []

  defp valid_message_tag?(["p", pubkey | rest]) do
    valid_pubkey?(pubkey) and valid_tag_tail?(rest)
  end

  defp valid_message_tag?(["e", event_id | rest]) do
    valid_hex_id?(event_id) and valid_tag_tail?(rest)
  end

  defp valid_message_tag?(["q", event_id | rest]) do
    valid_hex_id?(event_id) and valid_tag_tail?(rest)
  end

  defp valid_message_tag?(["subject", subject]) do
    bounded_binary?(subject, 0, @max_subject_bytes)
  end

  defp valid_message_tag?(_tag), do: false

  defp valid_tag_tail?(values) when is_list(values) do
    Enum.all?(values, &bounded_binary?(&1, 0, @max_tag_value_bytes))
  end

  defp valid_relay_list_tag?(["relay", relay_url]) when is_binary(relay_url) do
    is_binary(Protocol.normalize_relay_url(relay_url))
  end

  defp valid_relay_list_tag?(["alt", description]) do
    bounded_binary?(description, 1, @max_tag_value_bytes)
  end

  defp valid_relay_list_tag?(["client", identifier | rest]) do
    bounded_binary?(identifier, 1, @max_tag_value_bytes) and valid_tag_tail?(rest)
  end

  defp valid_relay_list_tag?(_tag), do: false

  defp valid_pubkey?(value), do: valid_hex_id?(value)

  defp valid_hex_id?(value) when is_binary(value),
    do: Regex.match?(~r/^[0-9a-f]{64}$/, value)

  defp valid_hex_id?(_value), do: false

  defp bounded_binary?(value, minimum, maximum) when is_binary(value) do
    byte_size(value) >= minimum and byte_size(value) <= maximum
  end

  defp bounded_binary?(_value, _minimum, _maximum), do: false

  defp invalid(message), do: {:error, "invalid", message}
end

# end of nostr/private_messages.ex
