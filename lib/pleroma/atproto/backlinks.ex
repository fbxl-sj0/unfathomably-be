# Unfathomably BE
# ----------------
#
# File: atproto/backlinks.ex
#
# Purpose:
#   Validate targeted reply references returned by a public ATProto backlink
#   index before asking the bridge to hydrate those records.
#
# Responsibilities:
#   - accept only bounded pages of records
#   - construct AT-URIs only for validated post records
#   - verify a fetched thread's direct parent before it is ingested
#
# This file intentionally does NOT fetch the global firehose, treat the index
# as authoritative, or delete local projections when an index omits a record.

defmodule Pleroma.ATProto.Backlinks do
  alias Pleroma.ATProto.Store
  alias Pleroma.ATProto.Validation

  @post_collection "app.bsky.feed.post"
  @max_page_records 100
  @max_imported_replies 10

  def reply_uris(target_uri, %{"records" => records})
      when is_binary(target_uri) and is_list(records) do
    with {:ok, _did, @post_collection, _rkey} <- Store.split_uri(target_uri),
         true <- length(records) <= @max_page_records do
      uris =
        records
        |> Enum.reduce([], fn record, acc ->
          case reply_uri(record) do
            nil -> acc
            uri -> [uri | acc]
          end
        end)
        |> Enum.reverse()
        |> Enum.uniq()
        |> Enum.take(@max_imported_replies)

      {:ok, uris}
    else
      false -> {:error, :backlink_page_too_large}
      _ -> {:error, :invalid_backlink_response}
    end
  end

  def reply_uris(_target_uri, _response), do: {:error, :invalid_backlink_response}

  def valid_reply_thread?(
        %{
          "thread" => %{
            "post" => %{
              "uri" => reply_uri,
              "record" => %{
                "reply" => %{"parent" => %{"uri" => parent_uri}}
              }
            }
          }
        },
        expected_reply_uri,
        expected_parent_uri
      )
      when is_binary(expected_reply_uri) and is_binary(expected_parent_uri) do
    with {:ok, _reply_did, @post_collection, _reply_rkey} <-
           Store.split_uri(expected_reply_uri),
         {:ok, _parent_did, @post_collection, _parent_rkey} <-
           Store.split_uri(expected_parent_uri) do
      reply_uri == expected_reply_uri and parent_uri == expected_parent_uri
    else
      _ -> false
    end
  end

  def valid_reply_thread?(_response, _reply_uri, _parent_uri), do: false

  defp reply_uri(%{
         "did" => did,
         "collection" => @post_collection,
         "rkey" => rkey
       })
       when is_binary(did) and byte_size(did) <= 128 and is_binary(rkey) and
              byte_size(rkey) in 1..512 do
    if Validation.valid_did?(did) do
      uri = "at://#{did}/#{@post_collection}/#{rkey}"

      case Store.split_uri(uri) do
        {:ok, ^did, @post_collection, ^rkey} -> uri
        _ -> nil
      end
    else
      nil
    end
  end

  defp reply_uri(_record), do: nil
end

# end of atproto/backlinks.ex
