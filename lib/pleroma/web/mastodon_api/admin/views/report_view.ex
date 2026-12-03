# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Unfathomably report_view.ex
# Renders staff report payloads and an additive plaintext comment representation.
# This view does not authorize reports or change the legacy comment field.

defmodule Pleroma.Web.MastodonAPI.Admin.ReportView do
  use Pleroma.Web, :view

  alias Pleroma.HTML
  alias Pleroma.Rule
  alias Pleroma.Web.AdminAPI.Report
  alias Pleroma.Web.CommonAPI.Utils
  alias Pleroma.Web.MastodonAPI.Admin.AccountView
  alias Pleroma.Web.MastodonAPI.InstanceView
  alias Pleroma.Web.MastodonAPI.StatusView

  def render("index.json", %{reports: reports}) do
    reports
    |> Enum.map(&Report.extract_report_info/1)
    |> Enum.map(&render(__MODULE__, "show.json", &1))
  end

  def render("show.json", %{
        report: report,
        user: account,
        account: target_account,
        assigned_account: assigned_account,
        statuses: statuses
      }) do
    created_at = Utils.to_masto_date(report.data["published"])

    content =
      case report.data["content"] do
        value when is_binary(value) -> HTML.filter_tags(value)
        _ -> nil
      end

    assigned_account =
      if assigned_account do
        AccountView.render("show.json", %{user: assigned_account})
      else
        nil
      end

    %{
      id: report.id,
      action_taken: report.data["state"] != "open",
      category: "other",
      comment: content,
      pleroma: %{comment_plaintext: render("comment.text", %{content: content})},
      created_at: created_at,
      updated_at: created_at,
      account: AccountView.render("show.json", %{user: account}),
      target_account: AccountView.render("show.json", %{user: target_account}),
      assigned_account: assigned_account,
      action_taken_by_account: nil,
      statuses:
        StatusView.render("index.json", %{
          activities: statuses,
          as: :activity
        }),
      rules: rules(Map.get(report.data, "rules", nil))
    }
  end

  def render("comment.text", %{content: content}) when is_binary(content) do
    # Sanitize before adding paragraph boundaries so tag-shaped attribute
    # values cannot be mistaken for structure. Decode only the text result.
    content
    |> HTML.filter_tags()
    |> String.replace(~r/<br\b[^>]*>|<\/(?:p|div|li|blockquote)>/i, "\n")
    |> HTML.strip_tags()
    |> HtmlEntities.decode()
    |> String.trim()
  end

  def render("comment.text", _), do: ""

  defp rules(nil) do
    []
  end

  defp rules(rule_ids) do
    rule_ids
    |> Rule.get()
    |> render_many(InstanceView, "rule.json", as: :rule)
  end
end

# End of report_view.ex
