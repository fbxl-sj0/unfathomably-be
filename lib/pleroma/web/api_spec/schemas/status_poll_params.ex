# Pleroma: A lightweight social networking server
# Copyright (c) 2017-2026 Pleroma and Unfathomably Authors
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ApiSpec.Schemas.StatusPollParams do
  @moduledoc """
  Defines the request schema shared by immediate and scheduled status polls.

  Keeping this schema independent prevents API operation and response schema
  modules from depending on each other during compilation.
  """

  alias OpenApiSpex.Schema
  alias Pleroma.Web.ApiSpec.Schemas.BooleanLike

  @spec schema() :: Schema.t()
  def schema do
    %Schema{
      nullable: true,
      type: :object,
      required: [:options, :expires_in],
      properties: %{
        options: %Schema{
          type: :array,
          items: %Schema{type: :string},
          description: "Array of possible answers. Must be provided with `poll[expires_in]`."
        },
        expires_in: %Schema{
          type: :integer,
          nullable: true,
          description:
            "Duration the poll should be open, in seconds. Must be provided with `poll[options]`"
        },
        multiple: %Schema{
          allOf: [BooleanLike],
          nullable: true,
          description: "Allow multiple choices?"
        },
        hide_totals: %Schema{
          allOf: [BooleanLike],
          nullable: true,
          description: "Hide vote counts until the poll ends?"
        }
      }
    }
  end
end

# end of lib/pleroma/web/api_spec/schemas/status_poll_params.ex
