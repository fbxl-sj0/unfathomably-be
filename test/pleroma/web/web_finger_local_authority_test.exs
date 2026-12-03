# Project: Unfathomably BE
# File: web_finger_local_authority_test.exs
# Purpose: Keep public WebFinger subjects bound to named local accounts.
# Responsibilities: Exercise cached actor fallbacks through JSON and XML routes.
# This file does not fetch peers, create production accounts or test portable proofs.

defmodule Pleroma.Web.WebFingerLocalAuthorityTest do
  use Pleroma.Web.ConnCase

  import Pleroma.Factory
  import Tesla.Mock

  alias Pleroma.Web.Endpoint

  setup_all do: clear_config([:instance, :federating], true)

  setup do
    mock(fn env -> flunk("Unexpected WebFinger network lookup: #{inspect(env.url)}") end)
    :ok
  end

  for {format, accept} <- [
        {"JSON", "application/jrd+json"},
        {"XML", "application/xrd+xml"}
      ] do
    @format format
    @accept accept

    test "#{format}: cached remote actor URLs do not become local account subjects" do
      user =
        insert(:user,
          local: false,
          nickname: "remote-author@remote.example",
          ap_id: "https://remote.example/users/remote-author"
        )

      build_conn()
      |> put_req_header("accept", @accept)
      |> get("/.well-known/webfinger", %{"resource" => user.ap_id})
      |> response(404)
    end

    test "#{format}: a local-looking actor URL does not grant local ownership" do
      user =
        insert(:user,
          local: false,
          nickname: "bridge-author@remote.example",
          ap_id: Endpoint.url() <> "/users/bridge-author"
        )

      build_conn()
      |> put_req_header("accept", @accept)
      |> get("/.well-known/webfinger", %{"resource" => user.ap_id})
      |> response(404)
    end

    test "#{format}: unnamed internal actors do not acquire an empty account subject" do
      user =
        insert(:user,
          local: true,
          nickname: nil,
          ap_id: Endpoint.url() <> "/internal/anonymous-webfinger"
        )

      build_conn()
      |> put_req_header("accept", @accept)
      |> get("/.well-known/webfinger", %{"resource" => user.ap_id})
      |> response(404)
    end

    test "#{format}: blank internal nicknames are not advertised as public accounts" do
      for nickname <- ["", " "] do
        user =
          insert(:user,
            local: true,
            nickname: nickname,
            ap_id: Endpoint.url() <> "/internal/webfinger-#{System.unique_integer([:positive])}"
          )

        build_conn()
        |> put_req_header("accept", @accept)
        |> get("/.well-known/webfinger", %{"resource" => user.ap_id})
        |> response(404)
      end
    end

    test "#{format}: named local accounts retain their URI and account discovery" do
      user = insert(:user, nickname: "native-webfinger-local")
      subject = "acct:#{user.nickname}@#{Pleroma.Web.WebFinger.domain()}"

      for resource <- [user.ap_id, subject] do
        conn =
          build_conn()
          |> put_req_header("accept", @accept)
          |> get("/.well-known/webfinger", %{"resource" => resource})

        case @format do
          "JSON" -> assert json_response(conn, 200)["subject"] == subject
          "XML" -> assert response(conn, 200) =~ "<Subject>#{subject}</Subject>"
        end
      end
    end

    test "#{format}: an unregistered hostless account alias is not invented" do
      build_conn()
      |> put_req_header("accept", @accept)
      |> get("/.well-known/webfinger", %{"resource" => "acct:anonymous"})
      |> response(404)
    end
  end
end

# end of web_finger_local_authority_test.exs
