# Project: Unfathomably ActivityPub poll closure
# File: question_closure_test.exs
# Purpose: Keep explicit closure terminal despite future scheduled expiry.
# Responsibilities: Actual validation and rejection before vote persistence.
# This file does not reject comments on ordinary historical events.
defmodule Pleroma.Web.ActivityPub.ObjectValidators.QuestionClosureTest do
  use Pleroma.DataCase, async: true

  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.ObjectValidators.QuestionValidator
  alias Pleroma.Web.CommonAPI

  setup do
    author = insert(:user)

    data = %{
      "id" => author.ap_id <> "/questions/closure",
      "type" => "Question",
      "actor" => author.ap_id,
      "attributedTo" => author.ap_id,
      "context" => author.ap_id <> "/contexts/closure",
      "to" => ["https://www.w3.org/ns/activitystreams#Public"],
      "cc" => [],
      "oneOf" => [%{"name" => "Yes"}, %{"name" => "No"}]
    }

    %{
      data: data,
      future:
        DateTime.utc_now()
        |> DateTime.add(3_600)
        |> DateTime.truncate(:second)
        |> DateTime.to_iso8601()
    }
  end

  test "boolean closure wins over a future scheduled end", %{data: data, future: future} do
    changeset =
      QuestionValidator.cast_and_validate(
        Map.merge(data, %{"closed" => true, "endTime" => future})
      )

    assert changeset.valid?
    closed = Ecto.Changeset.get_field(changeset, :closed)
    assert {:ok, time, _offset} = DateTime.from_iso8601(closed)
    refute DateTime.after?(time, DateTime.utc_now())
    before = Repo.aggregate(Activity, :count)

    assert {:error, "Poll has expired"} =
             CommonAPI.vote(insert(:user), %Object{data: Map.put(data, "closed", closed)}, [0])

    assert Repo.aggregate(Activity, :count) == before
  end

  test "a boolean close without an end time remains closed", %{data: data} do
    changeset = QuestionValidator.cast_and_validate(Map.put(data, "closed", true))
    assert changeset.valid?
    assert is_binary(Ecto.Changeset.get_field(changeset, :closed))
  end

  test "false closure retains a future scheduled end", %{data: data, future: future} do
    changeset =
      QuestionValidator.cast_and_validate(
        Map.merge(data, %{"closed" => false, "endTime" => future})
      )

    assert changeset.valid?
    assert Ecto.Changeset.get_field(changeset, :closed) == future
  end

  test "legacy boolean closure rejects votes without resolving other fields" do
    assert {:error, "Poll has expired"} =
             CommonAPI.vote(
               insert(:user),
               %Object{data: %{"type" => "Question", "closed" => true}},
               [0]
             )
  end

  test "date-based closure remains unchanged", %{data: data, future: future} do
    changeset = QuestionValidator.cast_and_validate(Map.put(data, "closed", future))
    assert changeset.valid?
    assert Ecto.Changeset.get_field(changeset, :closed) == future
  end
end

# end of question_closure_test.exs
