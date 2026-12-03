# Unfathomably book library API
# File: book_library_quality_operation.ex
# Document bounded diagnostics, explicit local corrections and exact cursors.
# Does not authorize callers, query libraries or repair catalogue records.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ApiSpec.Admin.BookLibraryQualityOperation do
  alias OpenApiSpex.Operation
  alias OpenApiSpex.Schema
  alias Pleroma.Web.ApiSpec.Schemas.ApiError

  import Pleroma.Web.ApiSpec.Helpers, only: [admin_api_params: 0, request_body: 3]

  def open_api_operation(:index) do
    %Operation{
      tags: ["Book library administration"],
      summary: "Inspect one library batch without changing any reading state",
      operationId: "AdminAPI.BookLibraryQualityController.index",
      security: [%{"oAuth" => ["admin:read"]}],
      parameters: [
        Operation.parameter(
          :limit,
          :query,
          %Schema{type: :integer, minimum: 1, maximum: 500, default: 100},
          "Maximum entries to inspect; this is not a full catalogue duplicate search"
        ),
        Operation.parameter(
          :after_id,
          :query,
          %Schema{type: :string, pattern: "^(0|[1-9][0-9]{0,18})$", maxLength: 19, default: "0"},
          "Opaque next_cursor from the previous batch; keep it as text"
        )
        | admin_api_params()
      ],
      responses: %{
        200 => Operation.response("Read-only batch report", "application/json", report()),
        400 => Operation.response("Invalid options", "application/json", ApiError),
        401 => Operation.response("Authentication required", "application/json", ApiError),
        403 =>
          Operation.response(
            "Administrator and admin:read scope required",
            "application/json",
            ApiError
          ),
        503 =>
          Operation.response("Database temporarily unavailable", "application/json", ApiError)
      }
    }
  end

  def open_api_operation(action) when action in [:show, :correct] do
    scope = if action == :show, do: "admin:read", else: "admin:write"

    %Operation{
      tags: ["Book library administration"],
      summary:
        if(action == :show,
          do: "Review local library details",
          else: "Correct local library details without publishing"
        ),
      operationId: "AdminAPI.BookLibraryQualityController.#{action}",
      security: [%{"oAuth" => [scope]}],
      parameters: [
        Operation.parameter(:id, :path, identity(), "Exact library entry ID", required: true)
        | admin_api_params()
      ],
      requestBody: if(action == :correct, do: correction_body()),
      responses: %{
        200 =>
          Operation.response(
            "Current local details and opaque revision",
            "application/json",
            entry()
          ),
        400 =>
          Operation.response("Invalid correction or remote library", "application/json", ApiError),
        401 => Operation.response("Authentication required", "application/json", ApiError),
        403 =>
          Operation.response(
            "Administrator and matching scope required",
            "application/json",
            ApiError
          ),
        404 => Operation.response("Entry not found", "application/json", ApiError),
        409 =>
          Operation.response("Entry changed; reload its revision", "application/json", ApiError),
        422 => Operation.response("Unsupported stored metadata", "application/json", ApiError),
        503 => Operation.response("Database unavailable", "application/json", ApiError)
      }
    }
  end

  defp correction_body do
    request_body(
      "Explicit local presentation correction",
      %Schema{
        type: :object,
        required: [:expected_revision, :fields],
        additionalProperties: false,
        properties: %{
          expected_revision: %Schema{
            type: :string,
            minLength: 64,
            maxLength: 64,
            pattern: "^[0-9a-f]{64}$"
          },
          fields: %Schema{
            type: :object,
            minProperties: 1,
            maxProperties: 6,
            additionalProperties: false,
            properties: presentation_properties(true)
          }
        }
      },
      required: true
    )
  end

  defp presentation_properties(nullable) do
    Map.new([:title, :subtitle, :author, :image, :isbn, :published_at], fn field ->
      {field, %Schema{type: :string, maxLength: 2048, nullable: nullable}}
    end)
  end

  defp entry do
    %Schema{
      type: :object,
      required: [
        :entry_id,
        :reader,
        :book_uri,
        :revision,
        :presentation,
        :invalid_fields,
        :remote_issues,
        :shelf,
        :progress,
        :progress_mode,
        :started_at,
        :finished_at
      ],
      properties: %{
        entry_id: identity(),
        reader: %Schema{
          type: :object,
          required: [:id, :acct],
          properties: %{id: %Schema{type: :string}, acct: %Schema{type: :string}}
        },
        book_uri: %Schema{type: :string, maxLength: 2048},
        revision: %Schema{type: :string, minLength: 64, maxLength: 64, pattern: "^[0-9a-f]{64}$"},
        presentation: %Schema{
          type: :object,
          additionalProperties: false,
          properties: presentation_properties(false)
        },
        invalid_fields: %Schema{type: :array, maxItems: 6, items: %Schema{type: :string}},
        remote_issues: %Schema{type: :array, maxItems: 6, items: %Schema{type: :string}},
        shelf: %Schema{type: :string, enum: ["to-read", "reading", "read", "stopped-reading"]},
        progress: %Schema{type: :integer, minimum: 0, maximum: 2_147_483_647, nullable: true},
        progress_mode: %Schema{type: :string, enum: ["page", "percent"], nullable: true},
        started_at: %Schema{type: :string, nullable: true},
        finished_at: %Schema{type: :string, nullable: true}
      }
    }
  end

  defp identity do
    %Schema{type: :string, pattern: "^(0|[1-9][0-9]{0,18})$", maxLength: 19}
  end

  defp report do
    %Schema{
      type: :object,
      required: [
        :entries_checked,
        :issues,
        :duplicate_candidates,
        :next_cursor,
        :has_more,
        :duplicate_scope
      ],
      properties: %{
        entries_checked: %Schema{type: :integer, minimum: 0, maximum: 500},
        next_cursor: identity(),
        has_more: %Schema{type: :boolean},
        duplicate_scope: %Schema{type: :string, enum: ["same_reader_current_page"]},
        issues: %Schema{
          type: :array,
          maxItems: 500,
          items: %Schema{
            type: :object,
            required: [:entry_id, :fields],
            properties: %{
              entry_id: identity(),
              fields: %Schema{type: :array, maxItems: 6, items: %Schema{type: :string}}
            }
          }
        },
        duplicate_candidates: %Schema{
          type: :array,
          maxItems: 1500,
          items: %Schema{
            type: :object,
            required: [:entry_ids],
            properties: %{
              entry_ids: %Schema{type: :array, minItems: 2, maxItems: 500, items: identity()}
            }
          }
        }
      }
    }
  end
end

# end of book_library_quality_operation.ex
