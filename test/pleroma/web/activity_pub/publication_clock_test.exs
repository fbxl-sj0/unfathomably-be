# Unfathomably ActivityPub - publication_clock_test.exs
# Verifies publication-envelope clocks independently of wrapped object history.
# Covers local persistence and UTC revision metadata, not wall-clock changes,
# remote delivery or content-edit authorization.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.PublicationClockTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Activity
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.ActivityPub.Builder
  alias Pleroma.Web.ActivityPub.ObjectValidators.UndoValidator
  alias Pleroma.Web.ActivityPub.ObjectValidators.UpdateValidator

  import Pleroma.Factory

  @historic "2024-05-06T07:08:09Z"

  test "an Undo has its own publication time rather than the wrapped activity's time" do
    actor = insert(:user)

    original = %Activity{
      actor: actor.ap_id,
      local: true,
      recipients: [actor.ap_id],
      data: %{
        "id" => actor.ap_id <> "/activities/historic-like",
        "type" => "Like",
        "actor" => actor.ap_id,
        "object" => actor.ap_id <> "/objects/note",
        "to" => [actor.ap_id],
        "cc" => [],
        "published" => @historic
      }
    }

    before = DateTime.utc_now()
    assert {:ok, data, _meta} = Builder.undo(actor, original)
    assert {:ok, undo, _meta} = ActivityPub.persist(data, local: true)
    assert_current_utc(undo.data["published"], before)
    assert original.data["published"] == @historic

    if is_map(undo.data["object"]) do
      assert undo.data["object"]["published"] == @historic
    else
      assert undo.data["object"] == original.data["id"]
    end
  end

  test "an authorization-only Update carries a fresh envelope revision" do
    actor = insert(:user)

    object = %{
      "id" => actor.ap_id <> "/objects/authorization-revision",
      "type" => "Note",
      "actor" => actor.ap_id,
      "attributedTo" => actor.ap_id,
      "content" => "Unchanged original content",
      "to" => [actor.ap_id],
      "cc" => [],
      "published" => @historic,
      "updated" => @historic,
      "quoteAuthorization" => actor.ap_id <> "/quote-authorizations/new"
    }

    before = DateTime.utc_now()
    assert {:ok, data, _meta} = Builder.update(actor, object)
    assert {:ok, update, _meta} = ActivityPub.persist(data, local: true)
    assert_current_utc(update.data["published"], before)
    assert_current_utc(update.data["updated"], before)
    assert update.data["object"]["published"] == @historic
    assert update.data["object"]["updated"] == @historic
    assert update.data["object"]["content"] == object["content"]
  end

  test "envelope date casting normalizes offsets and rejects malformed supplied values" do
    wire = "2026-01-02T03:04:05+02:00"
    canonical = "2026-01-02T01:04:05Z"
    changeset = UpdateValidator.cast_data(%{"published" => wire, "updated" => wire})
    assert changeset.valid?
    assert changeset.changes.published == canonical
    assert changeset.changes.updated == canonical
    assert UndoValidator.cast_data(%{"published" => wire}).changes.published == canonical

    for invalid <- [[], %{}, true, "not-a-date"] do
      refute UpdateValidator.cast_data(%{"published" => invalid}).valid?
      refute UpdateValidator.cast_data(%{"updated" => invalid}).valid?
      refute UndoValidator.cast_data(%{"published" => invalid}).valid?
    end

    # Dates are optional on older peers. Validate values that are supplied
    # without making a new requirement for otherwise undated activities.
    assert UpdateValidator.cast_data(%{}).valid?
    assert UndoValidator.cast_data(%{}).valid?
  end

  defp assert_current_utc(value, before) do
    assert is_binary(value)
    assert {:ok, timestamp, 0} = DateTime.from_iso8601(value)
    # Native wire timestamps may have whole-second precision; retain that
    # precision when checking the interval rather than accepting an old date.
    assert DateTime.compare(timestamp, DateTime.truncate(before, :second)) in [:eq, :gt]
    assert DateTime.compare(timestamp, DateTime.utc_now()) in [:eq, :lt]
  end
end

# end of publication_clock_test.exs
