# Project: Unfathomably BE
# File: web_finger_custom_handle_test.exs
# Purpose: Exercise independently confirmed cross-domain WebFinger handles.
# Responsibilities: Check bounded discovery and reject unproven actor claims.
# This file does not test profile rendering or perform live discovery.

defmodule Pleroma.Web.WebFingerCustomHandleTest do
  use Pleroma.DataCase, async: false

  import Tesla.Mock

  alias Pleroma.Web.WebFinger

  @actor "https://actor.alias.example/users/alice"
  @subject "acct:alice@handle.alias.example"

  test "the handle domain independently confirms the subject and actor" do
    answer = document(@subject, @actor)
    mock_domains(%{"actor.alias.example" => answer, "handle.alias.example" => answer})

    assert {:ok, %{"subject" => @subject, "ap_id" => @actor}} =
             WebFinger.finger("alice@actor.alias.example")
  end

  test "a different actor on the claimed domain does not confirm identity" do
    mock_domains(%{
      "actor.alias.example" => document(@subject, @actor),
      "handle.alias.example" => document(@subject, "https://other.alias.example/users/alice")
    })

    assert {:error, _} = WebFinger.finger("alice@actor.alias.example")
  end

  test "an unavailable claimed domain is not a verified identity" do
    mock_domains(%{
      "actor.alias.example" => document(@subject, @actor),
      "handle.alias.example" => {:error, :timeout}
    })

    assert {:error, _} = WebFinger.finger("alice@actor.alias.example")
  end

  test "two missing actor links cannot confirm each other" do
    answer = document(@subject, nil)
    mock_domains(%{"actor.alias.example" => answer, "handle.alias.example" => answer})

    assert {:error, _} = WebFinger.finger("alice@actor.alias.example")
  end

  test "the confirmation domain cannot delegate to a third domain" do
    mock_domains(%{
      "actor.alias.example" => document(@subject, @actor),
      "handle.alias.example" => document("acct:alice@third.alias.example", @actor)
    })

    assert {:error, _} = WebFinger.finger("alice@actor.alias.example")
  end

  defp document(subject, actor) do
    %{
      "subject" => subject,
      "links" => [%{"rel" => "self", "type" => "application/activity+json", "href" => actor}]
    }
  end

  defp mock_domains(domains) do
    mock(fn %{url: url} ->
      mock_response(URI.parse(url), domains)
    end)
  end

  defp mock_response(%URI{path: "/.well-known/host-meta"}, _domains) do
    %Tesla.Env{status: 404, body: ""}
  end

  defp mock_response(%URI{host: host}, domains) do
    case Map.fetch!(domains, host) do
      {:error, _} = error ->
        error

      answer ->
        %Tesla.Env{
          status: 200,
          headers: [{"content-type", "application/jrd+json"}],
          body: Jason.encode!(answer)
        }
    end
  end
end

# end of web_finger_custom_handle_test.exs
