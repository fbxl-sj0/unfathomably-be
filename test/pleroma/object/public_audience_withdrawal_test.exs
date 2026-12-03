# Unfathomably public audience withdrawal
# File: public_audience_withdrawal_test.exs
# Purpose: Prove ordered access withdrawal and revocation of derived artifacts.
# Responsibilities: Audience shape, persisted envelopes, cache and HTTP access.
# These fixtures do not contact peers or modify production data.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Object.PublicAudienceWithdrawalTest do
  use Pleroma.Web.ConnCase, async: false
  use Oban.Testing, repo: Pleroma.Repo

  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Object.PublicAudienceWithdrawal
  alias Pleroma.Object.Updater
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.ActivityPub.ObjectValidators.UpdateValidator
  alias Pleroma.Web.ActivityPub.SideEffects
  alias Pleroma.Web.ActivityPub.Visibility

  @public "https://www.w3.org/ns/activitystreams#Public"

  setup do
    clear_config([:instance, :federating], true)
    clear_config([:restrict_unauthenticated, :activities, :local], false)
    clear_config([:restrict_unauthenticated, :activities, :remote], false)
    clear_config([:activitypub, :authorized_fetch_mode], false)
    clear_config([:static_fe, :enabled], true)

    owner = insert(:user)
    recipient = insert(:user)
    activity = insert(:note_activity, user: owner)
    object = Object.normalize(activity, fetch: false)

    %{owner: owner, recipient: recipient, activity: activity, object: object}
  end

  describe "explicit withdrawal shape" do
    test "a complete audience replacement advances the access edit", context do
      incoming = withdrawal(context)
      result = Updater.make_new_object_data_from_update_object(context.object.data, incoming)

      assert result.updated
      assert result.updated_data["to"] == [context.recipient.ap_id]
      assert result.updated_data["cc"] == []
      assert result.updated_data["updated"] == incoming["updated"]
      assert result.updated_data["content"] == context.object.data["content"]
      refute PublicAudienceWithdrawal.public?(result.updated_data)
    end

    test "omitted to is not an access withdrawal", context do
      incoming = context |> withdrawal() |> Map.delete("to")
      result = Updater.make_new_object_data_from_update_object(context.object.data, incoming)
      assert PublicAudienceWithdrawal.public?(result.updated_data)
    end

    test "omitted cc is not an access withdrawal", context do
      incoming = context |> withdrawal() |> Map.delete("cc")
      result = Updater.make_new_object_data_from_update_object(context.object.data, incoming)
      assert PublicAudienceWithdrawal.public?(result.updated_data)
    end

    test "explicit null fields withdraw public access", context do
      incoming = context |> withdrawal() |> Map.merge(%{"to" => nil, "cc" => nil})
      result = Updater.make_new_object_data_from_update_object(context.object.data, incoming)
      assert result.updated_data["to"] == []
      assert result.updated_data["cc"] == []
      refute PublicAudienceWithdrawal.public?(result.updated_data)
    end

    test "a scalar recipient is normalized", context do
      incoming = context |> withdrawal() |> Map.put("to", context.recipient.ap_id)
      result = Updater.make_new_object_data_from_update_object(context.object.data, incoming)
      assert result.updated_data["to"] == [context.recipient.ap_id]
    end

    test "duplicate recipients do not duplicate a grant", context do
      incoming =
        context
        |> withdrawal()
        |> Map.put("to", [context.recipient.ap_id, context.recipient.ap_id])

      result = Updater.make_new_object_data_from_update_object(context.object.data, incoming)
      assert result.updated_data["to"] == [context.recipient.ap_id]
    end

    test "malformed recipient fields cannot remove public access", context do
      for value <- [
            "",
            7,
            %{"id" => context.recipient.ap_id},
            [context.recipient.ap_id, nil],
            [<<255>>],
            <<255>>
          ] do
        incoming = context |> withdrawal() |> Map.put("to", value)
        result = Updater.make_new_object_data_from_update_object(context.object.data, incoming)
        assert PublicAudienceWithdrawal.public?(result.updated_data)
      end
    end

    test "public in cc retains the public grant", context do
      incoming = context |> withdrawal() |> Map.put("cc", [@public])
      result = Updater.make_new_object_data_from_update_object(context.object.data, incoming)
      assert PublicAudienceWithdrawal.public?(result.updated_data)
    end

    test "public in to retains the public grant", context do
      incoming = context |> withdrawal() |> Map.put("to", [@public])
      result = Updater.make_new_object_data_from_update_object(context.object.data, incoming)
      assert PublicAudienceWithdrawal.public?(result.updated_data)
    end

    test "equal timestamps cannot withdraw a grant", context do
      incoming =
        context
        |> withdrawal()
        |> Map.put("updated", context.object.data["updated"] || context.object.data["published"])

      result = Updater.make_new_object_data_from_update_object(context.object.data, incoming)
      refute result.updated
      assert PublicAudienceWithdrawal.public?(result.updated_data)
    end

    test "an older timestamp cannot withdraw a grant", context do
      incoming = context |> withdrawal() |> Map.put("updated", "2000-01-01T00:00:00Z")
      result = Updater.make_new_object_data_from_update_object(context.object.data, incoming)
      refute result.updated
      assert PublicAudienceWithdrawal.public?(result.updated_data)
    end

    test "an ordinary newer edit cannot republish a withdrawn status", context do
      restricted =
        context.object.data
        |> Map.merge(%{
          "to" => [context.recipient.ap_id],
          "cc" => [],
          "updated" => "2026-01-01T00:00:00Z"
        })

      incoming =
        restricted
        |> Map.merge(%{
          "to" => [@public],
          "cc" => [],
          "content" => "Still private",
          "updated" => "2026-01-01T00:00:01Z"
        })

      result = Updater.make_new_object_data_from_update_object(restricted, incoming)
      refute PublicAudienceWithdrawal.public?(result.updated_data)
      assert result.updated_data["to"] == [context.recipient.ap_id]
      assert result.updated_data["content"] == "Still private"
    end

    test "withdrawal removes hidden recipients and public audience but keeps its group",
         context do
      original =
        Map.merge(context.object.data, %{
          "bto" => ["https://old.example/bto"],
          "bcc" => ["https://old.example/bcc"],
          "audience" => [@public, "https://group.example/group"]
        })

      incoming = withdrawal(%{context | object: %{context.object | data: original}})
      result = Updater.make_new_object_data_from_update_object(original, incoming)
      refute Map.has_key?(result.updated_data, "bto")
      refute Map.has_key?(result.updated_data, "bcc")
      assert result.updated_data["audience"] == ["https://group.example/group"]
    end

    test "merge-based objects also clear stale hidden and public grants", context do
      current =
        context
        |> withdrawal()
        |> Map.merge(%{"bto" => [@public], "bcc" => [@public], "audience" => @public})

      sanitized = PublicAudienceWithdrawal.sanitize(context.object.data, current)
      refute Map.has_key?(sanitized, "bto")
      refute Map.has_key?(sanitized, "bcc")
      assert sanitized["audience"] == []
    end
  end

  describe "derived access projections" do
    test "all author-owned Create envelopes lose the public recipient", context do
      alias_activity = duplicate_create(context, context.owner.ap_id)
      foreign = duplicate_create(context, insert(:user).ap_id)
      updated = persist_withdrawal(context)

      for id <- [context.activity.id, alias_activity.id] do
        create = Activity.get_by_id(id)
        refute @public in create.recipients
        assert context.recipient.ap_id in create.recipients
        assert create.data["to"] == updated.data["to"]
        assert create.data["cc"] == []
      end

      assert @public in Activity.get_by_id(foreign.id).recipients
    end

    test "an embedded canonical Create object is refreshed", context do
      embedded =
        context.activity
        |> Ecto.Changeset.change(
          data: Map.put(context.activity.data, "object", context.object.data)
        )
        |> Repo.update!()

      updated = persist_withdrawal(context)
      create = Activity.get_by_id(embedded.id)
      assert create.data["object"] == updated.data
      refute PublicAudienceWithdrawal.public?(create.data["object"])
    end

    test "pending public deliveries are cancelled without cancelling executing deliveries",
         context do
      alias_activity = duplicate_create(context, context.owner.ap_id)
      queued = publisher_job(alias_activity, "available")
      executing = publisher_job(context.activity, "executing")
      other = publisher_job(insert(:note_activity), "available")

      persist_withdrawal(context)

      assert Repo.get!(Oban.Job, queued.id).state == "cancelled"
      assert Repo.get!(Oban.Job, executing.id).state == "executing"
      assert Repo.get!(Oban.Job, other.id).state == "available"
    end

    test "the ordered lock prevents a stale public representation from winning", context do
      updated = persist_withdrawal(context)
      stale = Map.put(context.object.data, "updated", context.object.data["published"])

      assert {:ok, current, false} =
               Updater.do_update_and_invalidate_cache(context.object, stale)

      assert current.data["to"] == updated.data["to"]
      refute PublicAudienceWithdrawal.public?(current.data)
    end

    test "cached HTML for every Create alias is invalidated", context do
      alias_activity = duplicate_create(context, context.owner.ap_id)

      for activity <- [context.activity, alias_activity] do
        assert Activity.HTML.get_cached_stripped_html_for_activity(
                 "Old public text",
                 activity,
                 "withdrawal"
               ) ==
                 "Old public text"
      end

      persist_withdrawal(context)

      for activity <- [context.activity, alias_activity] do
        assert Activity.HTML.get_cached_stripped_html_for_activity(
                 "Fresh restricted text",
                 activity,
                 "withdrawal"
               ) ==
                 "Fresh restricted text"
      end
    end

    test "object cache contains only the accepted restricted representation", context do
      assert {:ok, _} = Object.set_cache(context.object)
      updated = persist_withdrawal(context)
      assert Object.normalize(context.object.data["id"], fetch: false).data == updated.data
    end

    test "anonymous activity and object access are revoked while a recipient retains access",
         context do
      assert Visibility.visible_for_user?(context.activity, nil)
      updated = persist_withdrawal(context)
      create = Activity.get_by_ap_id_with_object(context.activity.data["id"])

      refute Visibility.visible_for_user?(create, nil)
      refute Visibility.is_public?(updated)
      assert Visibility.visible_for_user?(create, context.recipient)
    end

    test "anonymous status and static notice HTTP requests stop returning content",
         %{conn: conn} = context do
      status_path = "/api/v1/statuses/" <> context.activity.id
      notice_path = "/notice/" <> context.activity.id
      assert get(conn, status_path).status == 200
      assert get(conn, notice_path).status == 200

      persist_withdrawal(context)

      assert get(conn, status_path).status == 404
      assert get(conn, notice_path).status == 404
    end

    test "the ActivityPub object endpoint stops serving a withdrawn public object",
         %{conn: conn} = context do
      path = URI.parse(context.object.data["id"]).path
      ap_conn = put_req_header(conn, "accept", "application/activity+json")
      assert get(ap_conn, path).status == 200

      persist_withdrawal(context)

      assert get(ap_conn, path).status in [403, 404]
    end

    test "a foreign Update actor cannot withdraw the author's public grant", context do
      attacker = insert(:user)
      data = update_envelope(context, attacker.ap_id)
      changeset = UpdateValidator.cast_and_validate(data, local: false)

      refute changeset.valid?
      assert Keyword.has_key?(changeset.errors, :object)
      assert PublicAudienceWithdrawal.public?(Object.get_by_ap_id(context.object.data["id"]).data)
    end

    test "an authorized Update schedules a post-commit cache refresh", context do
      data = update_envelope(context, context.owner.ap_id)
      changeset = UpdateValidator.cast_and_validate(data, local: false)
      assert changeset.valid?

      activity =
        %Activity{
          data: data,
          actor: context.owner.ap_id,
          local: false,
          recipients: [context.recipient.ap_id]
        }
        |> Repo.insert!()

      assert {:ok, _activity, meta} =
               SideEffects.handle(activity, local: false, object_data: data["object"])

      assert meta[:object_cache_refreshes] == [context.object.data["id"]]

      assert PublicAudienceWithdrawal.withdrawn?(
               context.object.data,
               Object.get_by_ap_id(context.object.data["id"]).data
             )
    end
  end

  defp withdrawal(%{object: object, recipient: recipient}) do
    {:ok, published, _offset} =
      DateTime.from_iso8601(object.data["updated"] || object.data["published"])

    object.data
    |> Map.merge(%{
      "to" => [recipient.ap_id],
      "cc" => [],
      "updated" => published |> DateTime.add(1, :second) |> DateTime.to_iso8601()
    })
  end

  defp persist_withdrawal(context) do
    assert {:ok, updated, true} =
             Updater.do_update_and_invalidate_cache(context.object, withdrawal(context))

    updated
  end

  defp duplicate_create(context, actor) do
    id = context.activity.data["id"] <> "/" <> Ecto.UUID.generate()
    data = context.activity.data |> Map.merge(%{"id" => id, "actor" => actor})
    {recipients, _to, _cc} = ActivityPub.get_recipients(data)

    %Activity{data: data, actor: actor, local: true, recipients: recipients}
    |> Repo.insert!()
  end

  defp publisher_job(activity, state) do
    %Oban.Job{
      worker: "Pleroma.Workers.PublisherWorker",
      queue: "federator_outgoing",
      state: state,
      args: %{
        "op" => "publish_one",
        "module" => "Elixir.Pleroma.Web.ActivityPub.Publisher",
        "params" => %{"id" => activity.data["id"], "json" => Jason.encode!(activity.data)}
      }
    }
    |> Repo.insert!()
  end

  defp update_envelope(context, actor) do
    %{
      "id" => context.owner.ap_id <> "/updates/" <> Ecto.UUID.generate(),
      "type" => "Update",
      "actor" => actor,
      "to" => [context.recipient.ap_id],
      "cc" => [],
      "object" => withdrawal(context)
    }
  end
end

# end of public_audience_withdrawal_test.exs
