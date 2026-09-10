# Unfathomably BE
#
# File: publisher_worker_timeout_test.exs
#
# Purpose:
#   Verify that publisher jobs retain bounded deadlines without terminating a
#   single-inbox HTTP request while it still owns a pooled connection.
#
# This file intentionally does not test delivery behavior or HTTP retries.

defmodule Pleroma.Workers.PublisherWorkerTimeoutTest do
  use Pleroma.DataCase, async: true

  alias Oban.Job
  alias Pleroma.Workers.PublisherWorker

  test "allows fanout and one-inbox delivery to finish bounded HTTP work" do
    assert PublisherWorker.timeout(%Job{args: %{"op" => "publish"}}) == :timer.minutes(5)

    assert PublisherWorker.timeout(%Job{args: %{"op" => "publish_one"}}) ==
             :timer.seconds(60)
  end

  test "honors valid configured and per-job deadlines" do
    clear_config([PublisherWorker, :publish_timeout_ms], :timer.seconds(75))

    assert PublisherWorker.timeout(%Job{args: %{"op" => "publish"}}) == :timer.seconds(75)

    assert PublisherWorker.timeout(%Job{
             args: %{"op" => "publish_one", "timeout" => :timer.seconds(20)}
           }) == :timer.seconds(20)
  end
end

# end of publisher_worker_timeout_test.exs
