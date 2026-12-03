# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: report.ex
# Purpose: Extract report-owned evidence independently of the live object lifecycle.
# Does not authorize staff access or restore deleted objects to public storage.

defmodule Pleroma.Web.AdminAPI.Report do
  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.User

  def extract_report_info(
        %{data: %{"actor" => actor, "object" => [account_ap_id | status_ap_ids]}} = report
      ) do
    user = User.get_cached_by_ap_id(actor)
    account = User.get_cached_by_ap_id(account_ap_id)

    assigned_account =
      if Map.has_key?(report.data, "assigned_account") do
        User.get_cached_by_id(report.data["assigned_account"])
      end

    statuses =
      status_ap_ids
      |> Enum.reject(&is_nil(&1))
      |> Enum.map(fn
        act when is_map(act) ->
          # A report snapshot describes what was reported, not the latest edit
          # or Tombstone. Keep it private and independent of live object lookup.
          make_fake_activity(act, account_ap_id)

        act when is_binary(act) ->
          Activity.get_create_by_object_ap_id_with_object(act) ||
            Activity.get_by_ap_id_with_object(act)
      end)

    %{
      report: report,
      user: user,
      account: account,
      statuses: statuses,
      assigned_account: assigned_account
    }
  end

  defp make_fake_activity(act, actor) do
    %Activity{
      actor: actor,
      id: "pleroma:fake:#{act["id"]}",
      data: %{
        "actor" => actor,
        "type" => "Create",
        "to" => [],
        "cc" => [],
        "object" => act["id"],
        "published" => act["published"],
        "id" => act["id"],
        "context" => "pleroma:fake"
      },
      recipients: [actor],
      object: %Object{
        data: %{
          "actor" => actor,
          "type" => "Note",
          "content" => act["content"],
          "published" => act["published"],
          "to" => [],
          "cc" => [],
          "id" => act["id"],
          "context" => "pleroma:fake"
        }
      }
    }
  end
end

# end of report.ex
