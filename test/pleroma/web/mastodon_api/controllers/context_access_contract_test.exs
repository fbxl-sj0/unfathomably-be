# Project: Unfathomably Mastodon thread API
# File: context_access_contract_test.exs
# Purpose: Keep unauthorized thread reads ahead of all hydration side effects.
# Responsibilities: Root authority for ordinary and paged thread endpoints.
# This file does not run a browser or perform remote federation delivery.

defmodule Pleroma.Web.MastodonAPI.ContextAccessContractTest do
  use Pleroma.DataCase, async: false

  import Mock
  import Pleroma.Factory

  alias Pleroma.NativeVisibilityContractFixture, as: Fixture
  alias Pleroma.Web.MastodonAPI.StatusController
  alias Pleroma.Web.MastodonAPI.StatusView
  alias Pleroma.Workers.NostrThreadFetchWorker
  alias Pleroma.Workers.NostrThreadRepairWorker
  alias Pleroma.Workers.RemoteRepliesFetcherWorker

  setup do
    clear_config([:restrict_unauthenticated, :activities, :local], false)
    clear_config([:restrict_unauthenticated, :activities, :remote], false)
    %{author: insert(:user), viewer: insert(:user)}
  end

  for action <- [:context, :context_ancestors, :context_descendants],
      viewer_type <- [:anonymous, :stranger, :pending] do
    test "#{action} rejects #{viewer_type} before hydration", context do
      post = Fixture.note(context.author, :private)

      viewer =
        case unquote(viewer_type) do
          :anonymous ->
            nil

          :stranger ->
            context.viewer

          :pending ->
            Fixture.follow(context.viewer, context.author, :follow_pending)
            context.viewer
        end

      with_mocks [
        {RemoteRepliesFetcherWorker, [:passthrough],
         [enqueue_for_context: fn _, _ -> flunk("Unauthorized reply hydration") end]},
        {NostrThreadFetchWorker, [:passthrough],
         [enqueue_for_activity: fn _ -> flunk("Unauthorized Nostr hydration") end]},
        {NostrThreadRepairWorker, [:passthrough],
         [enqueue_for_activity: fn _ -> flunk("Unauthorized Nostr repair") end]}
      ] do
        result =
          apply(StatusController, unquote(action), [
            Fixture.conn(viewer, StatusView),
            %{id: post.id}
          ])

        assert result == {:error, :not_found}
      end
    end
  end

  for action <- [:context, :context_ancestors, :context_descendants] do
    test "#{action} retains authorized owner access", context do
      post = Fixture.note(context.author, :private)

      conn =
        apply(StatusController, unquote(action), [
          Fixture.conn(context.author, StatusView),
          %{id: post.id}
        ])

      assert conn.status == 200
      assert is_map(Jason.decode!(conn.resp_body)) or is_list(Jason.decode!(conn.resp_body))
    end
  end
end

# End of context_access_contract_test.exs.
