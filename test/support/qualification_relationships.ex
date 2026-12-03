# Project: Unfathomably application qualification
# File: qualification_relationships.ex
# Purpose: Compose real relationship operations for owned remote workers.
# Responsibilities: Transaction-local policy reads and competing pending claims.
# Does not implement alternate follow policy or deliver protocol activities.

defmodule Pleroma.QualificationRelationships do
  @moduledoc false
  alias Pleroma.FollowingRelationship
  alias Pleroma.Repo
  alias Pleroma.User

  def follow_and_read(source, target) do
    result = FollowingRelationship.follow(source, target)
    %{result: result, addresses: User.following(source)}
  end

  def follow_and_unfollow(source, target) do
    {:ok, _, _} = FollowingRelationship.follow(source, target)
    FollowingRelationship.unfollow(source, target)
  end

  def decide_pending(source, target, decision)
      when decision in [:follow_accept, :follow_reject] do
    case FollowingRelationship.lock_pending_request(source, target) do
      nil -> :absent
      _request -> FollowingRelationship.update(source, target, decision)
    end
  end

  def physical_delete(target) do
    Repo.delete!(target)
    User.invalidate_cache(target)
    User.invalidate_relationship_target_cache(target.ap_id)
  end

  def refresh_address(target, address) do
    target
    |> Ecto.Changeset.change(follower_address: address)
    |> User.update_and_set_cache()
  end
end

# end of qualification_relationships.ex
