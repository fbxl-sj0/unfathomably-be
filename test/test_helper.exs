# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Project: Unfathomably test lifecycle
# File: test_helper.exs
# Purpose: Initialize ordinary tests and stop any owned federation peers.
# Responsibilities: Mock setup, default exclusions and suite cleanup.
# Does not authorize HA qualification or production storage cleanup.

os_exclude = if :os.type() == {:unix, :darwin}, do: [skip_on_mac: true], else: []
# The structured launcher calls ExUnit.run/0 itself. Registering an exit-time
# autorun would run an empty second suite and overwrite its completed evidence.
ExUnit.start(
  autorun: is_nil(System.get_env("UNFATHOMABLY_QUALIFICATION_REPORT")),
  exclude: [:federated, :erratic, :ha_qualification] ++ os_exclude
)

Ecto.Adapters.SQL.Sandbox.mode(Pleroma.Repo, :manual)

Mox.defmock(Pleroma.ReverseProxy.ClientMock, for: Pleroma.ReverseProxy.Client)
Mox.defmock(Pleroma.GunMock, for: Pleroma.Gun)

{:ok, _} = Application.ensure_all_started(:ex_machina)

ExUnit.after_suite(fn _results ->
  Pleroma.Cluster.stop_all()
  uploads = Pleroma.Config.get([Pleroma.Uploaders.Local, :uploads], "test/uploads")
  File.rm_rf!(uploads)
end)

# end of test_helper.exs
