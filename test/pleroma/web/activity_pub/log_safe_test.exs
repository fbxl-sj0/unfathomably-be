# Pleroma: A lightweight social networking server
# Copyright (c) 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.LogSafeTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  alias Pleroma.Web.ActivityPub.LogSafe
  alias Pleroma.Web.ActivityPub.MRF.DropPolicy

  test "activity summaries omit content and bound untrusted identifiers" do
    id = "https://remote.example/activities/" <> String.duplicate("x", 300)

    summary =
      LogSafe.activity(%{
        "type" => "Create",
        "id" => id,
        "actor" => %{"id" => "private embedded actor"},
        "object" => %{"content" => "private post body"}
      })

    assert summary =~ "type=\"Create\""
    assert summary =~ "id=\"https://remote.example/activities/"
    refute summary =~ "private"
    refute summary =~ String.duplicate("x", 300)
  end

  test "validation reasons reveal field names but not rejected values" do
    changeset = %Ecto.Changeset{errors: [content: {"private post body", []}]}

    assert LogSafe.reason(changeset) == {:invalid_fields, [:content]}

    assert LogSafe.reason({:error, {:validate, changeset}}) ==
             {:validate, {:invalid_fields, [:content]}}

    assert LogSafe.reason({:error, {:validate, {:error, changeset}}}) ==
             {:validate, {:invalid_fields, [:content]}}

    assert LogSafe.reason({:error, {:http, 403}}) == {:http, 403}
    assert LogSafe.reason({:error, {:reject, %{"content" => "private"}}}) == :reject
  end

  test "drop policy logs identity without the rejected activity body" do
    activity = %{
      "type" => "Create",
      "id" => "https://remote.example/activities/123",
      "object" => %{"content" => "private post body"}
    }

    log =
      capture_log([level: :debug], fn ->
        assert {:reject, ^activity} = DropPolicy.filter(activity)
      end)

    assert log =~ "https://remote.example/activities/123"
    refute log =~ "private post body"
  end
end

# end of log_safe_test.exs
