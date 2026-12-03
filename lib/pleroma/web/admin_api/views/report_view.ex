# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: report_view.ex
# Purpose: Render staff report evidence and moderation notes.
# Does not relax public status visibility or authorize incoming HTTP requests.

defmodule Pleroma.Web.AdminAPI.ReportView do
  use Pleroma.Web, :view

  alias Pleroma.HTML
  alias Pleroma.Rule
  alias Pleroma.User
  alias Pleroma.Web.AdminAPI
  alias Pleroma.Web.AdminAPI.Report
  alias Pleroma.Web.CommonAPI.Utils
  alias Pleroma.Web.MastodonAPI.InstanceView
  alias Pleroma.Web.MastodonAPI.StatusView

  defdelegate merge_account_views(user), to: AdminAPI.AccountView

  def render("index.json", %{reports: reports, for: reviewer}) do
    %{
      reports:
        reports[:items]
        |> Enum.map(&Report.extract_report_info/1)
        |> Enum.map(&render(__MODULE__, "show.json", Map.put(&1, :for, reviewer))),
      total: reports[:total]
    }
  end

  def render("show.json", %{
        report: report,
        user: user,
        account: account,
        statuses: statuses,
        for: reviewer,
        assigned_account: assigned_account
      }) do
    created_at = Utils.to_masto_date(report.data["published"])

    content =
      unless is_nil(report.data["content"]) do
        HTML.filter_tags(report.data["content"])
      else
        nil
      end

    assigned_account =
      if assigned_account do
        merge_account_views(assigned_account)
      end

    %{
      id: report.id,
      actor_ap_id: report.data["actor"],
      account_ap_id: List.first(report.data["object"] || []),
      account: merge_account_views(account),
      actor: merge_account_views(user),
      content: content,
      created_at: created_at,
      statuses:
        statuses
        |> Enum.map(&StatusView.render("staff_snapshot.json", %{activity: &1, for: reviewer}))
        |> Enum.reject(&is_nil/1),
      state: report.data["state"],
      notes: render(__MODULE__, "index_notes.json", %{notes: report.report_notes}),
      assigned_account: assigned_account,
      rules: rules(Map.get(report.data, "rules", nil))
    }
  end

  def render("index_notes.json", %{notes: notes}) when is_list(notes) do
    Enum.map(notes, &render(__MODULE__, "show_note.json", Map.from_struct(&1)))
  end

  def render("index_notes.json", _), do: []

  def render("show_note.json", %{
        id: id,
        content: content,
        user_id: user_id,
        inserted_at: inserted_at
      }) do
    user = User.get_by_id(user_id)

    %{
      id: id,
      content: content,
      user: merge_account_views(user),
      created_at: Utils.to_masto_date(inserted_at)
    }
  end

  defp rules(nil) do
    []
  end

  defp rules(rule_ids) do
    rule_ids
    |> Rule.get()
    |> render_many(InstanceView, "rule.json", as: :rule)
  end
end

# end of report_view.ex
