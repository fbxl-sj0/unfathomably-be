# Pleroma: A lightweight social networking server
# Copyright (c) 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.ObjectValidators.PollOptionTest do
  use Pleroma.DataCase, async: true

  alias Pleroma.Web.ActivityPub.ObjectValidators.AnswerValidator
  alias Pleroma.Web.ActivityPub.ObjectValidators.QuestionOptionsValidator

  import Pleroma.Factory

  setup do
    insert(:user, local: false, ap_id: "https://remote.example/users/voter")
    author = insert(:user, local: false, ap_id: "https://remote.example/users/author")

    poll =
      insert(:note,
        user: author,
        data: %{
          "id" => "https://remote.example/polls/1",
          "type" => "Question",
          "to" => ["https://www.w3.org/ns/activitystreams#Public"],
          "cc" => []
        }
      )

    insert(:note_activity,
      user: author,
      note: poll,
      local: false,
      recipients: ["https://www.w3.org/ns/activitystreams#Public"]
    )

    :ok
  end

  test "Question options and Answer votes decode the same HTML entities" do
    option =
      QuestionOptionsValidator.changeset(%QuestionOptionsValidator{}, %{
        "name" => "Cats &amp; dogs",
        "type" => "Note"
      })

    answer =
      AnswerValidator.cast_and_validate(%{
        "id" => "https://remote.example/answers/1",
        "type" => "Answer",
        "actor" => "https://remote.example/users/voter",
        "name" => "Cats &amp; dogs",
        "inReplyTo" => "https://remote.example/polls/1",
        "to" => ["https://remote.example/users/author"]
      })

    assert Ecto.Changeset.get_change(option, :name) == "Cats & dogs"
    assert Ecto.Changeset.get_change(answer, :name) == "Cats & dogs"
  end

  test "keeps markup-looking option and vote names as plain text" do
    names = ["<", ">", "&", "<strong>whatever</strong>", "boobs <"]

    names
    |> Enum.with_index()
    |> Enum.each(fn {name, index} ->
      option =
        QuestionOptionsValidator.changeset(%QuestionOptionsValidator{}, %{
          "name" => name,
          "type" => "Note"
        })

      answer =
        AnswerValidator.cast_and_validate(%{
          "id" => "https://remote.example/answers/#{index}",
          "type" => "Answer",
          "actor" => "https://remote.example/users/voter",
          "name" => name,
          "inReplyTo" => "https://remote.example/polls/1",
          "to" => ["https://remote.example/users/author"]
        })

      assert option.valid?
      assert answer.valid?
      assert Ecto.Changeset.get_change(option, :name) == name
      assert Ecto.Changeset.get_change(answer, :name) == name
    end)
  end
end

# end of poll_option_test.exs
