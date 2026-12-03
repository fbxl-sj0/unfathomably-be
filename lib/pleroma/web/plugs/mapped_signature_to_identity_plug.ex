# Unfathomably BE - mapped_signature_to_identity_plug.ex
# Maps verified request signers to users and checks payload actor identity.
# Owns identity mapping, not signature verification or object authorization.
# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.Plugs.MappedSignatureToIdentityPlug do
  alias Pleroma.Helpers.AuthHelper
  alias Pleroma.Helpers.UriHelper
  alias Pleroma.Signature
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.Utils

  import Plug.Conn
  require Logger

  def init(options), do: options

  def call(%{assigns: %{user: %User{}}} = conn, _opts), do: conn

  # if this has payload make sure it is signed by the same actor that made it
  def call(%{assigns: %{valid_signature: true}, params: %{"actor" => actor}} = conn, _opts) do
    with key_actor_id when is_binary(key_actor_id) <- key_actor_id_from_conn(conn),
         actor_id <- Utils.get_ap_id(actor),
         {:user, %User{} = user} <- {:user, user_from_key_actor_id(key_actor_id)},
         {:user_match, true} <- {:user_match, UriHelper.equivalent?(user.ap_id, actor_id)} do
      conn
      |> assign(:user, user)
      |> AuthHelper.skip_oauth()
    else
      :missing ->
        conn

      :invalid ->
        Logger.debug("Failed to map identity from signature (invalid key id)")
        Logger.debug("key_id=#{inspect(key_id_from_conn(conn))}, actor=#{inspect(actor)}")
        assign(conn, :valid_signature, false)

      {:user_match, false} ->
        Logger.debug("Failed to map identity from signature (payload actor mismatch)")
        Logger.debug("key_id=#{inspect(key_id_from_conn(conn))}, actor=#{inspect(actor)}")
        assign(conn, :valid_signature, false)

      # remove me once testsuite uses mapped capabilities instead of what we do now
      {:user, nil} ->
        Logger.debug("Failed to map identity from signature (lookup failure)")
        Logger.debug("key_id=#{inspect(key_id_from_conn(conn))}, actor=#{inspect(actor)}")
        assign(conn, :valid_signature, false)
    end
  end

  # no payload, probably a signed fetch
  def call(%{assigns: %{valid_signature: true}} = conn, _opts) do
    with key_actor_id when is_binary(key_actor_id) <- key_actor_id_from_conn(conn),
         %User{} = user <- user_from_key_actor_id(key_actor_id) do
      conn
      |> assign(:user, user)
      |> AuthHelper.skip_oauth()
    else
      :missing ->
        conn

      _ ->
        Logger.debug("Failed to map identity from signature (no payload actor mismatch)")
        Logger.debug("key_id=#{inspect(key_id_from_conn(conn))}")
        assign(conn, :valid_signature, false)
    end
  end

  # no signature at all
  def call(conn, _opts), do: conn

  # HTTPSignaturePlug resolved this identity for the verified request. Repeating
  # key discovery can fail or return different WebFinger data between plugs.
  # An actor_id on an unsigned or failed request is only a claim, not evidence.
  defp key_actor_id_from_conn(%{
         assigns: %{valid_signature: true, actor_id: actor_id}
       })
       when is_binary(actor_id) and actor_id != "",
       do: actor_id

  defp key_actor_id_from_conn(conn) do
    case Signature.get_actor_id(conn) do
      {:ok, ap_id} when is_binary(ap_id) ->
        ap_id

      {:error, nil} ->
        :missing

      _ ->
        :invalid
    end
  end

  defp key_id_from_conn(conn) do
    case key_actor_id_from_conn(conn) do
      key_actor_id when is_binary(key_actor_id) -> key_actor_id
      _ -> nil
    end
  end

  defp user_from_key_actor_id(key_actor_id) do
    with {:ok, %User{} = user} <- User.get_or_fetch_by_ap_id(key_actor_id) do
      user
    else
      _ ->
        nil
    end
  end
end

# end of mapped_signature_to_identity_plug.ex
