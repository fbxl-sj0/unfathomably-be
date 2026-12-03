# Project: Unfathomably actor metadata
# File: reposter_account_contract_test.exs
# Purpose: Preserve explicit reposting-account declarations without bot guesses.
# Responsibilities: Strict booleans, actor extension retention and API distinction.
# This file does not challenge accounts, moderate users or contact peers.

defmodule Pleroma.Web.ActivityPub.ReposterAccountContractTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.Web.ActivityPub.ActorExtensions
  alias Pleroma.Web.MastodonAPI.AccountView

  test "a true declaration survives bounded actor extraction" do
    actor = %{"id" => "https://peer.example/users/copier", "type" => "Person", "reposter" => true}
    assert ActorExtensions.reposter?(ActorExtensions.extract(actor))
  end

  test "missing, malformed and false declarations are not inferred" do
    for value <- [
          nil,
          %{},
          [],
          %{"reposter" => false},
          %{"reposter" => "true"},
          %{"reposter" => 1}
        ] do
      refute ActorExtensions.reposter?(value)
    end
  end

  test "reposting metadata does not change the account bot flag" do
    user = insert(:user, actor_type: "Person", actor_extensions: %{"reposter" => true})

    assert %{pleroma: %{reposter: true}, bot: false} =
             AccountView.render("show.json", %{user: user, for: user})
  end

  test "a service without the declaration is a bot but not a reposting account" do
    user = insert(:user, actor_type: "Service", actor_extensions: %{})

    assert %{pleroma: %{reposter: false}, bot: true} =
             AccountView.render("show.json", %{user: user, for: user})
  end
end

# end of reposter_account_contract_test.exs
