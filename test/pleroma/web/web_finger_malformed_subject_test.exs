# Project: Unfathomably BE
# File: web_finger_malformed_subject_test.exs
# Purpose: Keep malformed remote account subjects out of actor hydration.
# Responsibilities: Exercise nickname-based discovery against an invalid JRD.
# This file does not test successful actor fetching or remote profile updates.

defmodule Pleroma.Web.WebFingerMalformedSubjectTest do
  use Pleroma.DataCase, async: false

  import Tesla.Mock

  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActivityPub

  @webfinger_url "https://pawoo.net/.well-known/webfinger?resource=acct:pekorino@pawoo.net"
  @actor "https://pawoo.net/users/pekorino"

  setup do: clear_config([:instance, :federating], true)

  test "does not hydrate an actor when the WebFinger subject has no username" do
    assert_malformed_subject_rejected("acct:@pawoo.net")
  end

  test "does not hydrate an actor when the WebFinger subject has no domain" do
    assert_malformed_subject_rejected("acct:pekorino@")
  end

  defp assert_malformed_subject_rejected(subject) do
    parent = self()

    mock(fn
      %{url: @webfinger_url} ->
        send(parent, :webfinger_response_used)

        {:ok,
         %Tesla.Env{
           status: 200,
           body:
             Jason.encode!(%{
               "subject" => subject,
               "links" => [
                 %{
                   "rel" => "self",
                   "type" => "application/activity+json",
                   "href" => @actor
                 }
               ]
             }),
           headers: [{"content-type", "application/jrd+json"}]
         }}

      %{url: @actor} ->
        send(parent, :actor_fetch_attempted)
        {:error, :unexpected_actor_fetch}

      _request ->
        {:error, :unexpected_request}
    end)

    assert {:error, _reason} = ActivityPub.make_user_from_nickname("pekorino@pawoo.net")
    assert_received :webfinger_response_used
    refute_received :actor_fetch_attempted
    assert is_nil(User.get_by_ap_id(@actor))
  end
end

# end of web_finger_malformed_subject_test.exs
