# Project: Unfathomably BE
# File: receiver_retry_integrity_test.exs
# Purpose: Preserve bounded federation retries across partial batch outcomes.
# Responsibilities: Error precedence, stable identities and infrastructure classification.
# Does not contact remote peers or change production queues.

defmodule Pleroma.Workers.ReceiverRetryIntegrityTest do
  use Pleroma.DataCase, async: false

  import Mock

  alias Pleroma.Web.Federator
  alias Pleroma.Workers.ReceiverWorker

  @actor "https://forum.example/c/news"
  @database_codes [
    :serialization_failure,
    :deadlock_detected,
    :lock_not_available,
    :admin_shutdown,
    :crash_shutdown,
    :cannot_connect_now,
    :too_many_connections,
    :connection_failure
  ]

  setup do
    clear_config([:instance, :federating], true)
  end

  test "a terminal sibling cannot mask a retryable batch item in either order" do
    for order <- [["retry", "reject"], ["reject", "retry"]] do
      params = batch(order)

      with_mock Federator,
        perform: fn :incoming_ap_doc, activity ->
          if String.ends_with?(activity["object"]["id"], "/retry"),
            do: {:error, {:http, 503}},
            else: {:error, {:http, 403}}
        end do
        assert {:error, {:http, 503}} = ReceiverWorker.perform(job(params))
      end
    end
  end

  test "all terminal batch items retain normal rejection behavior" do
    with_mock Federator, perform: fn :incoming_ap_doc, _ -> {:error, {:http, 403}} end do
      assert {:cancel, {:http, 403}} = ReceiverWorker.perform(job(batch(["first", "last"])))
    end
  end

  test "already accepted siblings are successful duplicates on the next attempt" do
    params = batch(["accepted", "retry"])
    parent = self()

    with_mock Federator,
      perform: fn :incoming_ap_doc, activity ->
        send(parent, {:first_attempt, activity["id"]})

        if String.ends_with?(activity["object"]["id"], "/retry"),
          do: {:error, :timeout},
          else: {:ok, :accepted}
      end do
      assert {:error, :timeout} = ReceiverWorker.perform(job(params))
    end

    assert_receive {:first_attempt, first_id}
    assert_receive {:first_attempt, second_id}
    refute first_id == second_id

    with_mock Federator,
      perform: fn :incoming_ap_doc, activity ->
        send(parent, {:second_attempt, activity["id"]})

        if String.ends_with?(activity["object"]["id"], "/accepted"),
          do: {:error, :already_present},
          else: {:ok, :recovered}
      end do
      assert {:ok, [:already_present, :recovered]} =
               ReceiverWorker.perform(%Oban.Job{job(params) | attempt: 2})
    end

    assert_receive {:second_attempt, ^first_id}
    assert_receive {:second_attempt, ^second_id}
  end

  test "successful results retain wire order" do
    with_mock Federator,
      perform: fn :incoming_ap_doc, activity ->
        {:ok, activity["object"]["id"]}
      end do
      assert {:ok, ["https://forum.example/items/first", "https://forum.example/items/last"]} =
               ReceiverWorker.perform(job(batch(["first", "last"])))
    end
  end

  test "raised programming defects remain visible to Oban" do
    with_mock Federator, perform: fn :incoming_ap_doc, _ -> raise "pipeline defect" end do
      assert_raise RuntimeError, "pipeline defect", fn ->
        ReceiverWorker.perform(job(batch(["first"])))
      end
    end
  end

  for code <- @database_codes do
    @code code
    test "wrapped database #{@code} uses the existing retry budget" do
      error = %Postgrex.Error{postgres: %{code: @code}}
      result = {:error, {:validate_object, {:error, error}}}

      with_mock Federator, perform: fn :incoming_ap_doc, _ -> result end do
        assert ^result = ReceiverWorker.perform(job(single()))
      end
    end
  end

  test "wrapped connection outages are not validation rejections" do
    error = %DBConnection.ConnectionError{message: "connection unavailable"}
    result = {:error, {:validate, {:error, error}}}

    with_mock Federator, perform: fn :incoming_ap_doc, _ -> result end do
      assert ^result = ReceiverWorker.perform(job(single()))
    end
  end

  test "permanent SQL errors are not promoted to transient infrastructure" do
    for code <- [
          :unique_violation,
          :check_violation,
          :insufficient_privilege,
          :invalid_text_representation
        ] do
      error = %Postgrex.Error{postgres: %{code: code}}

      with_mock Federator, perform: fn :incoming_ap_doc, _ -> {:error, {:validate, error}} end do
        expected =
          if code == :invalid_text_representation,
            do: {:terminal_database_data_error, "22P02"},
            else: error

        assert {:cancel, ^expected} = ReceiverWorker.perform(job(single()))
      end
    end
  end

  test "real incoming enqueue uses the configured finite attempt budget" do
    clear_config([:workers, :retries, :federator_incoming], 5)
    assert {:ok, %Oban.Job{max_attempts: 5, attempt: 0}} = Federator.incoming_ap_doc(single())
  end

  defp job(params),
    do: %Oban.Job{
      attempt: 1,
      max_attempts: 5,
      args: %{"op" => "incoming_ap_doc", "params" => params}
    }

  defp single,
    do: %{
      "id" => "https://forum.example/activities/single",
      "type" => "Create",
      "actor" => @actor,
      "object" => %{"id" => "https://forum.example/items/single", "type" => "Note"}
    }

  defp batch(names),
    do: %{
      "id" => "https://forum.example/activities/batch",
      "type" => "Announce",
      "actor" => @actor,
      "object" =>
        Enum.map(names, fn name ->
          %{
            "id" => "https://forum.example/items/" <> name,
            "type" => "Note",
            "audience" => @actor
          }
        end)
    }
end

# end of receiver_retry_integrity_test.exs
