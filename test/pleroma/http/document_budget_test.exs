# Unfathomably BE - document_budget_test.exs
# Purpose: Prove ownership and finite limits independently of HTTP adapters.
# Responsibilities: Retry/hop/body accounting, isolation, deadlines and teardown.
# Does not claim stock federation, native OS cancellation or production readiness.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.HTTP.DocumentBudgetTest do
  use ExUnit.Case, async: true

  alias Pleroma.HTTP.DocumentBudget, as: Budget

  test "a completed operation retires its private ETS budget" do
    parent = self()

    assert :ok =
             Budget.run(fn token ->
               send(parent, token)
               :ok
             end)

    assert_receive token
    assert :ets.info(token.table) == :undefined
    refute Process.alive?(token.owner)
  end

  test "invalid budget limits never execute their callback" do
    parent = self()

    for options <- [[timeout: 0], [max_hops: 21], [max_requests: 97], [max_bytes: -1]] do
      assert {:error, :invalid_document_budget} =
               Budget.run(fn _ -> send(parent, :ran) end, options)
    end

    refute_received :ran
  end

  test "credential and malformed targets fail before starting a document" do
    for url <- ["http://user:pass@example.com/a", "file:///etc/passwd", "https:///bad", ""] do
      assert {:error, :invalid_address} = Budget.run(&Budget.start(&1, url))
    end
  end

  test "fragments cannot disguise a visited document" do
    assert {:error, :document_resolution_loop} =
             Budget.run(fn token ->
               :ok = Budget.start(token, "https://example.com/a#one")
               Budget.follow(token, "https://example.com/a#two")
             end)
  end

  test "twenty transitions are allowed but the twenty first is refused" do
    assert {:error, :document_resolution_limit} =
             Budget.run(fn token ->
               :ok = Budget.start(token, "https://example.com/0")
               for n <- 1..20, do: :ok = Budget.follow(token, "https://example.com/#{n}")
               Budget.follow(token, "https://example.com/21")
             end)
  end

  test "same target retries still consume physical request capacity" do
    assert {:error, :document_request_limit} =
             Budget.run(
               fn token ->
                 url = "https://example.com/a"
                 :ok = Budget.start(token, url)
                 :ok = Budget.prepare_request(token, url)
                 :ok = Budget.request(token, url)
                 :ok = Budget.prepare_request(token, url)
                 Budget.request(token, url)
               end,
               max_requests: 1
             )
  end

  test "bytes accumulate across all responses including empty bodies" do
    assert {:error, :document_body_limit} =
             Budget.run(
               fn token ->
                 :ok = Budget.response(token, nil)
                 :ok = Budget.response(token, "123")
                 :ok = Budget.response(token, "45")
                 Budget.response(token, "6")
               end,
               max_bytes: 5
             )
  end

  test "TLS retry may replay its exact prefix without resetting hop capacity" do
    assert {:error, :document_resolution_limit} =
             Budget.run(
               fn token ->
                 first = "https://example.com/a"
                 last = "https://example.com/b"
                 :ok = Budget.start(token, first)
                 :ok = Budget.prepare_request(token, first)
                 :ok = Budget.follow(token, last)
                 :ok = Budget.retry_request(token)
                 :ok = Budget.follow(token, last)
                 Budget.follow(token, "https://example.com/c")
               end,
               max_hops: 2
             )
  end

  test "TLS replay cannot revisit an unrelated earlier document" do
    assert {:error, :document_resolution_loop} =
             Budget.run(fn token ->
               first = "https://example.com/a"
               next = "https://example.com/b"
               :ok = Budget.start(token, first)
               :ok = Budget.prepare_request(token, first)
               :ok = Budget.follow(token, next)
               :ok = Budget.prepare_request(token, next)
               :ok = Budget.follow(token, "https://example.com/c")
               :ok = Budget.retry_request(token)
               Budget.follow(token, first)
             end)
  end

  test "a timed out operation loses both its worker and ETS state" do
    parent = self()

    assert {:error, :timeout} =
             Budget.run(
               fn token ->
                 send(parent, token)
                 Process.sleep(5_000)
               end,
               timeout: 50
             )

    assert_receive token
    refute Process.alive?(token.owner)
    assert :ets.info(token.table) == :undefined
  end

  test "caller termination retires the lookup worker and private budget" do
    parent = self()

    caller =
      spawn(fn ->
        Budget.run(fn token ->
          send(parent, token)
          Process.sleep(5_000)
        end)
      end)

    assert_receive token
    monitor = Process.monitor(token.owner)
    Process.exit(caller, :kill)
    assert_receive {:DOWN, ^monitor, :process, _pid, _reason}, 1_000
    assert :ets.info(token.table) == :undefined
  end

  test "a budget cannot be used by a different process" do
    assert {:error, :invalid_document_budget} =
             Budget.run(fn token ->
               Task.async(fn -> Budget.start(token, "https://example.com/a") end) |> Task.await()
             end)
  end

  test "concurrent operations cannot share their visited sets" do
    jobs =
      for _ <- 1..4 do
        Task.async(fn ->
          Budget.run(fn token ->
            :ok = Budget.start(token, "https://example.com/a")
            Budget.follow(token, "https://example.com/b")
          end)
        end)
      end

    assert Enum.map(jobs, &Task.await/1) == [:ok, :ok, :ok, :ok]
  end

  test "deterministic budget exhaustion remains terminal through wrapped errors" do
    for reason <- [
          :document_resolution_loop,
          :document_resolution_limit,
          :document_request_limit,
          :document_body_limit
        ] do
      assert Pleroma.Web.Federation.Churn.terminal_transport_error?(reason)

      assert Pleroma.Web.Federation.Churn.terminal_transport_error?(
               {:error, {:actor, {:error, reason}}}
             )
    end

    refute Pleroma.Web.Federation.Churn.terminal_transport_error?(:timeout)
  end
end

# end of document_budget_test.exs
