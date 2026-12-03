# Project: Unfathomably identity-proof presentation
# File: identity_proof_presentation_test.exs
# Purpose: Keep cached expired statements out of account and actor responses.
# Responsibilities: Mastodon account/endpoint and ActivityPub rendering coverage.
# This file does not verify signatures or create production user activities.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.IdentityProofPresentationTest do
  use Pleroma.Web.ConnCase, async: true

  import Pleroma.Factory

  alias Pleroma.Web.ActivityPub.UserView
  alias Pleroma.Web.MastodonAPI.AccountView

  setup do
    user = insert(:user)
    current = statement(user.ap_id)
    expired = statement(user.ap_id, -60)
    user = %{user | identity_proofs: [expired, current]}

    %{user: user, current: current, expired: expired}
  end

  test "account rendering omits expired cached proofs", %{user: user, current: current} do
    account = AccountView.render("show.json", %{user: user, for: user})

    assert get_in(account, [:pleroma, :identity_proofs]) == [current]
  end

  test "actor attachments preserve only current identity statements", %{
    user: user,
    current: current,
    expired: expired
  } do
    actor = UserView.render("user.json", %{user: user})

    assert current in actor["attachment"]
    refute expired in actor["attachment"]
  end

  test "identity-proofs API filters expiry without deleting cached evidence", %{
    user: user,
    current: current,
    expired: expired
  } do
    user =
      user
      |> Pleroma.Repo.reload!()
      |> Ecto.Changeset.change(identity_proofs: [expired, current])
      |> Pleroma.Repo.update!()

    %{conn: conn} = oauth_access(["read:accounts"])

    response = conn |> get("/api/v1/accounts/#{user.id}/identity_proofs") |> json_response(200)

    assert response == [current]
    assert Pleroma.Repo.get!(Pleroma.User, user.id).identity_proofs == [expired, current]
  end

  # These are previously verified cache fixtures. Signature verification is
  # exercised with real Ed25519 signatures and the independent FEP vector in
  # IdentityProofTest; the views must not rerun cryptography or mutate evidence.
  defp statement(actor, expiry_offset \\ 3_600) do
    subject = "did:key:z6MkrJVnaZkeFzdQyMZu1cgjg7k1pZZ6pvBQ7XJPt4swbTQ2"

    %{
      "type" => "VerifiableIdentityStatement",
      "subject" => subject,
      "alsoKnownAs" => actor,
      "proof" => %{
        "type" => "DataIntegrityProof",
        "cryptosuite" => "eddsa-jcs-2022",
        "created" => "2023-02-24T23:36:38Z",
        "verificationMethod" => subject,
        "proofPurpose" => "assertionMethod",
        "proofValue" => "previously-verified-test-cache",
        "expires" =>
          DateTime.utc_now() |> DateTime.add(expiry_offset, :second) |> DateTime.to_iso8601()
      }
    }
  end
end

# end of identity_proof_presentation_test.exs
