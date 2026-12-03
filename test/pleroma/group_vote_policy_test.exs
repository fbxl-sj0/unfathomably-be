defmodule Pleroma.GroupVotePolicyTest do
  use ExUnit.Case, async: true

  alias Pleroma.GroupVotePolicy

  describe "allows_vote?/5" do
    test "defaults missing policy fields and rows to the existing allow-all behavior" do
      assert GroupVotePolicy.allows_vote?(nil, :post, :upvote, false, false)
      assert GroupVotePolicy.allows_vote?(%{}, :comment, :downvote, false, false)
    end

    test "selects the independent post and comment vote modes" do
      settings = %{
        post_upvotes: "disabled",
        post_downvotes: "local",
        comment_upvotes: "subscribed",
        comment_downvotes: "all"
      }

      refute GroupVotePolicy.allows_vote?(settings, :post, :upvote, true, true)
      assert GroupVotePolicy.allows_vote?(settings, :post, :downvote, true, false)
      refute GroupVotePolicy.allows_vote?(settings, :post, :downvote, false, true)
      assert GroupVotePolicy.allows_vote?(settings, :comment, :upvote, false, true)
      refute GroupVotePolicy.allows_vote?(settings, :comment, :upvote, true, false)
      assert GroupVotePolicy.allows_vote?(settings, :comment, :downvote, false, false)
    end

    test "accepts atom modes from internal callers" do
      assert GroupVotePolicy.allows_vote?(%{post_upvotes: :local}, :post, :upvote, true, false)
      refute GroupVotePolicy.allows_vote?(%{post_upvotes: :local}, :post, :upvote, false, true)
    end

    test "fails closed for unknown modes, malformed settings, and unsupported vote types" do
      refute GroupVotePolicy.allows_vote?(
               %{post_upvotes: "future-mode"},
               :post,
               :upvote,
               true,
               true
             )

      refute GroupVotePolicy.allows_vote?(:invalid, :post, :upvote, true, true)
      refute GroupVotePolicy.allows_vote?(%{}, :event, :upvote, true, true)
      refute GroupVotePolicy.allows_vote?(%{}, :post, :boost, true, true)
    end
  end
end
