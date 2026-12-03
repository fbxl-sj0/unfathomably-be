# Pleroma: A lightweight social networking server
# Copyright Â© 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: rule_controller.ex
# Purpose: Authorize and validate persisted instance-rule mutations.
# Responsibilities: Strict lookup and ordinary validation responses.
# Excludes: Built-in flag registries and moderation decisions.
defmodule Pleroma.Web.AdminAPI.RuleController do
  use Pleroma.Web, :controller

  alias Pleroma.Repo
  alias Pleroma.Rule
  alias Pleroma.Web.Plugs.OAuthScopesPlug

  # PostgreSQL signed-bigint keys are represented as decimal strings.
  @maximum_rule_id 9_223_372_036_854_775_807
  @maximum_rule_id_bytes 19

  plug(Pleroma.Web.ApiSpec.CastAndValidate)

  plug(
    OAuthScopesPlug,
    %{scopes: ["admin:write"]}
    when action in [:create, :update, :delete]
  )

  plug(OAuthScopesPlug, %{scopes: ["admin:read"]} when action == :index)

  action_fallback(Pleroma.Web.AdminAPI.FallbackController)

  defdelegate open_api_operation(action), to: Pleroma.Web.ApiSpec.Admin.RuleOperation

  def index(conn, _) do
    rules =
      Rule.query()
      |> Repo.all()

    render(conn, "index.json", rules: rules)
  end

  def create(%{body_params: params} = conn, _) do
    result = %Rule{} |> Rule.changeset(params) |> Repo.insert()
    render_result(conn, result)
  end

  def update(%{body_params: params} = conn, %{id: id}) do
    with {:ok, rule} <- find_rule(id) do
      result = rule |> Rule.changeset(params) |> Repo.update()
      render_result(conn, result)
    end
  end

  def delete(conn, %{id: id}) do
    with {:ok, rule} <- find_rule(id),
         {:ok, _} <- Repo.delete(rule) do
      json(conn, %{})
    end
  end

  defp render_result(conn, {:ok, rule}), do: render(conn, "show.json", rule: rule)

  defp render_result(_conn, {:error, %Ecto.Changeset{}}) do
    {:error, "Rule text must not be blank and rule fields must be valid."}
  end

  defp find_rule(id) when is_binary(id) and byte_size(id) in 1..@maximum_rule_id_bytes do
    with {number, ""} when number > 0 and number <= @maximum_rule_id <- Integer.parse(id),
         true <- Integer.to_string(number) == id,
         %Rule{} = rule <- Rule.get(id) do
      {:ok, rule}
    else
      _ -> {:error, :not_found}
    end
  end

  defp find_rule(_id), do: {:error, :not_found}
end

# end of rule_controller.ex
