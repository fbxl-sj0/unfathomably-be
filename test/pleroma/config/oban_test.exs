# Unfathomably BE
# ----------------
#
# File: test/pleroma/config/oban_test.exs
#
# Purpose:
#   Verify startup repair of stale ConfigDB Oban schedules.
#
# Responsibilities:
#   - preserve operator-defined cron entries
#   - restore required native Nostr maintenance workers when Nostr is enabled
#   - leave Nostr workers absent when the integration is disabled
#   - retain core table cleanup after stale ConfigDB schedule overrides
#
# This file intentionally does NOT start Oban or execute scheduled jobs.

defmodule Pleroma.Config.ObanTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Config
  alias Pleroma.Config.Oban, as: ObanConfig

  test "restores required Nostr workers after a stale ConfigDB override" do
    cleanup_worker = Pleroma.Workers.Cron.ObanCleanupWorker

    clear_config([Pleroma.Nostr, :enabled], true)

    clear_config(Oban,
      repo: Pleroma.Repo,
      queues: [background: 1],
      crontab: [{"17 * * * *", cleanup_worker}]
    )

    ObanConfig.warn()

    crontab = Config.get(Oban)[:crontab]

    assert {"17 * * * *", cleanup_worker} in crontab
    assert {"*/10 * * * *", Pleroma.Workers.NostrProfileSweepWorker} in crontab
    assert {"*/30 * * * *", Pleroma.Workers.NostrCommunityDiscoveryWorker} in crontab
  end

  test "does not add native Nostr workers when Nostr is disabled" do
    clear_config([Pleroma.Nostr, :enabled], false)
    clear_config(Oban, repo: Pleroma.Repo, queues: [], crontab: [])

    ObanConfig.warn()

    crontab = Config.get(Oban)[:crontab]
    assert {"*/5 * * * *", Pleroma.Workers.Cron.SharedRateLimitCleanupWorker} in crontab
    assert {"29 * * * *", Pleroma.Workers.Cron.BlockSynchronizationStateCleanupWorker} in crontab

    refute Enum.any?(crontab, fn {_schedule, worker} ->
             worker in [
               Pleroma.Workers.NostrProfileSweepWorker,
               Pleroma.Workers.NostrCommunityDiscoveryWorker
             ]
           end)
  end

  test "preserves operator maintenance schedules and an explicitly disabled crontab" do
    worker = Pleroma.Workers.Cron.SharedRateLimitCleanupWorker
    clear_config(Oban, repo: Pleroma.Repo, queues: [], crontab: [{"1 * * * *", worker}])
    ObanConfig.warn()
    crontab = Config.get(Oban)[:crontab]
    assert Enum.filter(crontab, &(elem(&1, 1) == worker)) == [{"1 * * * *", worker}]

    Config.put([Oban, :crontab], false)
    ObanConfig.warn()
    assert Config.get([Oban, :crontab]) == false
  end

  test "isolates optional warming without changing operator limits" do
    clear_config(Oban, repo: Pleroma.Repo, queues: [background: 3], crontab: [])
    ObanConfig.warn()
    assert Config.get([Oban, :queues]) == [media_warming: 2, background: 3]

    Config.put([Oban, :queues], background: 3, media_warming: [limit: 1, paused: true])
    ObanConfig.warn()
    assert Config.get([Oban, :queues])[:media_warming] == [limit: 1, paused: true]
  end

  test "preserves an explicit shutdown of all queue producers" do
    clear_config(Oban, repo: Pleroma.Repo, queues: false, crontab: [])
    ObanConfig.warn()
    assert Config.get([Oban, :queues]) == false
  end
end

# end of test/pleroma/config/oban_test.exs
