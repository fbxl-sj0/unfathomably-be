# Project: Unfathomably outbound document resolution
# File: document_budget.ex
# Purpose: Charge each physical HTTP request and response to its owned budget.
# Responsibilities: Pre-adapter admission and aggregate response byte accounting.
# Does not follow links, choose identities or bypass public-address validation.
defmodule Pleroma.Tesla.Middleware.DocumentBudget do
  @moduledoc false
  @behaviour Tesla.Middleware
  alias Pleroma.HTTP.DocumentBudget

  @impl Tesla.Middleware
  def call(env, next, options) do
    budget = Keyword.get(options, :budget)

    with :ok <- DocumentBudget.request(budget, env.url),
         {:ok, response} <- Tesla.run(env, next),
         :ok <- DocumentBudget.response(budget, response.body) do
      {:ok, response}
    end
  end
end

# end of document_budget.ex
