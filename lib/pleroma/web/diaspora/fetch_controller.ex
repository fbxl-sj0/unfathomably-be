# Unfathomably BE
# ----------------
#
# File: web/diaspora/fetch_controller.ex
#
# Purpose:
#   Serve locally retained diaspora* entity XML by native type and GUID.
#
# Responsibilities:
#   - return only locally authored or previously verified stored entities
#   - require the requested type to match the retained record
#
# This file intentionally does NOT synthesize missing remote entities.

defmodule Pleroma.Web.Diaspora.FetchController do
  use Pleroma.Web, :controller

  alias Pleroma.Activity
  alias Pleroma.Diaspora.Protocol
  alias Pleroma.Diaspora.Record
  alias Pleroma.Diaspora.Store
  alias Pleroma.User

  def show(conn, %{"type" => type, "guid" => guid}) do
    case Store.get(guid) do
      %Record{type: native_type, raw_xml: xml, local: true, ap_activity_id: activity_id} =
          record ->
        with true <- fetch_type_matches?(type, native_type),
             %Activity{} = activity <- Activity.get_by_id(activity_id),
             true <- Pleroma.Web.ActivityPub.Visibility.is_public?(activity),
             %User{local: true, is_active: true} = actor <-
               User.get_cached_by_ap_id(activity.data["actor"]),
             true <- record.author == Pleroma.Diaspora.diaspora_id(actor),
             {:ok, envelope} <- Protocol.build_public_envelope(actor, xml) do
          conn
          |> put_resp_content_type("application/magic-envelope+xml")
          |> send_resp(200, envelope)
        else
          _ -> send_resp(conn, 404, "Not found")
        end

      _ ->
        send_resp(conn, 404, "Not found")
    end
  end

  defp fetch_type_matches?("post", type), do: type in ["status_message", "reshare"]

  defp fetch_type_matches?(type, type),
    do: type in ["status_message", "reshare", "comment", "like"]

  defp fetch_type_matches?(_requested, _stored), do: false
end

# end of web/diaspora/fetch_controller.ex
