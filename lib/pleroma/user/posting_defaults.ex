# Project: Unfathomably posting preferences
# File: posting_defaults.ex
# Purpose: Store and apply private Mastodon-compatible posting defaults.
# Responsibilities: Partial input, serialized settings merges and safe defaults.
# This file does not select email language, authenticate or render HTTP responses.
defmodule Pleroma.User.PostingDefaults do
  import Ecto.Query

  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.CommonAPI.Utils

  @app "unfathomably_post_defaults"
  @keys [:privacy, :sensitive, :language]

  def sensitive(user), do: settings(user)["sensitive"] == true

  def language(user), do: Utils.get_valid_language(settings(user)["language"])

  # The callback returns a tagged result, so validation failures roll back
  # without coupling preference persistence to controllers or Plug.Conn.
  def run(user, params, attrs, callback) do
    source = object(Map.get(params, :source, Map.get(params, "source")))

    patch =
      Enum.reduce(@keys, %{}, fn key, result ->
        case fetch(source, key) do
          {:ok, value} -> Map.put(result, key, value)
          :error -> result
        end
      end)

    if map_size(patch) == 0 do
      case callback.(user, attrs) do
        {:ok, result} -> result
        {:error, result} -> result
      end
    else
      Repo.transaction(fn ->
        current =
          Repo.one(from(u in User, where: u.id == ^user.id, lock: "FOR UPDATE")) ||
            Repo.rollback(:not_found)

        attrs = preferences(current, attrs, patch)

        case callback.(current, attrs) do
          {:ok, result} -> result
          {:error, result} -> Repo.rollback({:callback_error, result})
        end
      end)
      |> case do
        {:ok, result} -> result
        {:error, {:callback_error, result}} -> result
        {:error, reason} -> {:error, reason}
      end
    end
  end

  defp preferences(user, attrs, patch) do
    attrs =
      if Map.has_key?(patch, :privacy) && !Map.has_key?(attrs, :default_scope) do
        Map.put(attrs, :default_scope, patch.privacy)
      else
        attrs
      end

    private = Map.take(patch, [:sensitive, :language])

    if map_size(private) == 0 do
      attrs
    else
      store =
        Map.merge(object(user.pleroma_settings_store), object(attrs[:pleroma_settings_store]))

      prefs =
        Enum.reduce(private, object(store[@app]), fn
          {key, value}, prefs when value in [nil, ""] ->
            Map.delete(prefs, to_string(key))

          {:sensitive, value}, prefs when is_boolean(value) ->
            Map.put(prefs, "sensitive", value)

          {:language, value}, prefs ->
            case Utils.get_valid_language(value) do
              nil ->
                Repo.rollback(
                  Ecto.Changeset.add_error(
                    Ecto.Changeset.change(user),
                    :source,
                    "contains an unsupported posting language"
                  )
                )

              language ->
                Map.put(prefs, "language", language)
            end

          _invalid, _prefs ->
            Repo.rollback(
              Ecto.Changeset.add_error(
                Ecto.Changeset.change(user),
                :source,
                "contains an invalid posting preference"
              )
            )
        end)

      Map.put(attrs, :pleroma_settings_store, Map.put(store, @app, prefs))
    end
  end

  defp fetch(map, key) do
    case Map.fetch(map, key) do
      :error -> Map.fetch(map, Atom.to_string(key))
      value -> value
    end
  end

  defp settings(user), do: user.pleroma_settings_store |> object() |> Map.get(@app) |> object()
  defp object(%{} = value), do: value
  defp object(_), do: %{}
end

# end of posting_defaults.ex
