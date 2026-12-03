# Project: Unfathomably account relationship contracts
# File: user_relationship_identity_contract_test.exs
# Purpose: Keep temporary hydrated identities out of persisted relationship queries.
# Responsibilities: Check SQL and preloaded relationship lookup boundaries.
# This file does not fetch remote actors or publish federation activities.

defmodule Pleroma.UserRelationshipIdentityContractTest do
  use Pleroma.DataCase, async: true

  import Pleroma.Factory

  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.UserRelationship

  setup do
    %{source: insert(:user), target: insert(:user)}
  end

  test "SQL lookup rejects an unpersisted source", %{target: target} do
    refute UserRelationship.exists?(:mute, %User{}, target)
  end

  test "SQL lookup rejects an unpersisted target", %{source: source} do
    refute UserRelationship.exists?(:mute, source, %User{})
  end

  test "SQL lookup rejects two temporary identities" do
    refute UserRelationship.exists?(:mute, %User{}, %User{})
  end

  test "a dictionary cannot invent a relationship to an unpersisted target", %{source: source} do
    refute UserRelationship.exists?(
             [[:mute, source.id, nil]],
             :mute,
             source,
             %User{},
             fn _, _ -> flunk("temporary identities must not invoke a database fallback") end
           )
  end

  test "a dictionary cannot invent a relationship from an unpersisted source", %{target: target} do
    refute UserRelationship.exists?(
             [[:mute, nil, target.id]],
             :mute,
             %User{},
             target,
             fn _, _ -> flunk("temporary identities must not invoke a database fallback") end
           )
  end

  test "an unpersisted identity never invokes the optional lookup fallback", %{source: source} do
    refute UserRelationship.exists?(
             nil,
             :mute,
             source,
             %User{},
             fn _, _ -> flunk("temporary identities must not invoke a database fallback") end
           )
  end

  test "persisted dictionary relationships still match", %{source: source, target: target} do
    assert UserRelationship.exists?(
             [[:mute, source.id, target.id]],
             :mute,
             source,
             target,
             fn _, _ -> flunk("a populated dictionary must not query again") end
           )
  end

  test "persisted SQL relationships still match", %{source: source, target: target} do
    %UserRelationship{}
    |> UserRelationship.changeset(%{
      relationship_type: :mute,
      source_id: source.id,
      target_id: target.id
    })
    |> Repo.insert!()

    assert UserRelationship.exists?(:mute, source, target)
  end
end

# end of user_relationship_identity_contract_test.exs
